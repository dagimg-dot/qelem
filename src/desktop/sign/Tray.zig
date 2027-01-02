//! The tray icon, as a "StatusNotifierItem": what KDE and nearly every bar for
//! Wayland show. A click switches, and the menu does too. A click goes the way
//! of `qelem toggle`, because the keyboard is on another thread.
const std = @import("std");
const Layout = @import("session").Layout;
const dbus = @import("../dbus.zig");
const Control = @import("../Control.zig");
const mark = @import("mark.zig");

const Tray = @This();

const watcher = "org.kde.StatusNotifierWatcher";
const item_interface = "org.kde.StatusNotifierItem";
const menu_interface = "com.canonical.dbusmenu";
const item_path = "/StatusNotifierItem";
const menu_path = "/MenuBar";

connection: dbus.Connection,
state: State,
/// The icon files are installed, so the tray can give them its own colour.
installed: bool,
/// Goes up whenever the menu changes.
revision: u32 = 1,

/// What the icon and its menu show.
pub const State = struct { on: bool, layout: Layout };

pub fn open(tray: *Tray, state: State) dbus.Error!void {
    var buf: [512]u8 = undefined;
    try tray.connection.open(try busAddress(&buf));
    errdefer tray.connection.close();
    tray.state = state;
    tray.installed = iconsInstalled();
    tray.revision = 1;

    try tray.connection.hello();
    // The tray may come later than Qelem, or start again.
    var rule: dbus.Writer = .{};
    rule.string("type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0='" ++ watcher ++ "'");
    try tray.connection.callBus("AddMatch", "s", &rule);
    try tray.register();
}

fn register(tray: *Tray) dbus.Error!void {
    var body: dbus.Writer = .{};
    body.string(item_path);
    try tray.connection.send(.{
        .kind = .call,
        .path = "/StatusNotifierWatcher",
        .interface = watcher,
        .member = "RegisterStatusNotifierItem",
        .destination = watcher,
        .signature = "s",
    }, &body);
}

pub fn show(tray: *Tray, state: State) dbus.Error!void {
    tray.state = state;
    tray.revision +%= 1;
    for ([_][]const u8{ "NewIcon", "NewToolTip" }) |member| {
        try tray.connection.send(.{ .kind = .signal, .path = item_path, .interface = item_interface, .member = member }, &.{});
    }

    var body: dbus.Writer = .{};
    body.uint(tray.revision);
    body.uint(0);
    try tray.connection.send(.{ .kind = .signal, .path = menu_path, .interface = menu_interface, .member = "LayoutUpdated", .signature = "ui" }, &body);
}

const Method = enum { Get, GetAll, Activate, GetLayout, GetGroupProperties, AboutToShow, Event };

/// Answers one message. Waits for it if there is none.
pub fn handle(tray: *Tray) dbus.Error!void {
    var message = try tray.connection.receive();
    if (message.kind == .signal and std.mem.eql(u8, message.member, "NameOwnerChanged")) {
        _ = message.body.string();
        _ = message.body.string();
        const is_there = message.body.string().len > 0;
        return if (is_there) tray.register();
    }
    if (message.kind != .call) return;

    var answer: dbus.Writer = .{};
    var signature: []const u8 = "";
    switch (std.meta.stringToEnum(Method, message.member) orelse return tray.connection.unknown(message)) {
        .Get => {
            _ = message.body.string();
            const name = std.meta.stringToEnum(Property, message.body.string()) orelse return tray.connection.unknown(message);
            tray.property(&answer, name);
            signature = "v";
        },
        .GetAll => {
            const names = propertiesOf(message.body.string());
            const list = answer.array(8);
            for (names) |name| {
                answer.structure();
                answer.string(@tagName(name));
                tray.property(&answer, name);
            }
            answer.end(list);
            signature = "a{sv}";
        },
        .Activate => Control.tell(.toggle) catch {},
        .GetLayout => {
            const parent = message.body.uint();
            answer.uint(tray.revision);
            tray.menu(&answer, parent);
            signature = "u(ia{sv}av)";
        },
        .GetGroupProperties => {
            const list = answer.array(8);
            for (rows) |row| {
                answer.structure();
                answer.uint(@backingInt(row));
                tray.rowProperties(&answer, row);
            }
            answer.end(list);
            signature = "a(ia{sv})";
        },
        .AboutToShow => {
            answer.boolean(false);
            signature = "b";
        },
        .Event => {
            const row = std.enums.fromInt(Row, message.body.uint());
            if (std.mem.eql(u8, message.body.string(), "clicked")) switch (row orelse .line) {
                .amharic => Control.tell(.toggle) catch {},
                .default_layout => Control.tell(.default_layout) catch {},
                .power_geez_layout => Control.tell(.power_geez_layout) catch {},
                .quit => Control.tell(.quit) catch {},
                .line, .second_line => {},
            };
        },
    }
    try tray.connection.reply(message, signature, &answer);
}

const Property = enum { Category, Id, Title, Status, IconName, IconPixmap, ToolTip, ItemIsMenu, Menu, Version };

fn propertiesOf(interface: []const u8) []const Property {
    if (std.mem.eql(u8, interface, item_interface)) return &.{ .Category, .Id, .Title, .Status, .IconName, .IconPixmap, .ToolTip, .ItemIsMenu, .Menu };
    if (std.mem.eql(u8, interface, menu_interface)) return &.{.Version};
    return &.{};
}

/// Writes a variant.
fn property(tray: *const Tray, out: *dbus.Writer, name: Property) void {
    switch (name) {
        .Category => stringValue(out, "SystemServices"),
        .Id => stringValue(out, "qelem"),
        .Title => stringValue(out, "Qelem"),
        .Status => stringValue(out, "Active"),
        .IconName => stringValue(out, if (!tray.installed) "" else if (tray.state.on) "qelem-amharic-symbolic" else "qelem-english-symbolic"),
        .IconPixmap => {
            out.signature("a(iiay)");
            const pictures = out.array(8);
            if (!tray.installed) for ([_]u32{ 22, 44 }) |size| picture(out, size, tray.state.on);
            out.end(pictures);
        },
        .ToolTip => {
            out.signature("(sa(iiay)ss)");
            out.structure();
            out.string("");
            out.end(out.array(8));
            out.string(if (tray.state.on) "Qelem: Amharic" else "Qelem: English");
            out.string("");
        },
        .ItemIsMenu => {
            out.signature("b");
            out.boolean(false);
        },
        .Menu => {
            out.signature("o");
            out.string(menu_path);
        },
        .Version => {
            out.signature("u");
            out.uint(3);
        },
    }
}

fn stringValue(out: *dbus.Writer, text: []const u8) void {
    out.signature("s");
    out.string(text);
}

/// The red of the app's icon: it shows on dark and on light bars.
const red = [3]u8{ 0xe8, 0x4a, 0x2c };

/// Alpha, red, green and blue for each pixel.
fn picture(out: *dbus.Writer, size: u32, on: bool) void {
    out.structure();
    out.uint(size);
    out.uint(size);
    const pixels = out.array(1);
    for (0..size) |y| for (0..size) |x| {
        const alpha: u8 = @intFromFloat(@round(mark.cover(x, y, @floatFromInt(size), if (on) 1 else 0) * 255));
        out.raw(&.{ alpha, red[0], red[1], red[2] });
    };
    out.end(pixels);
}

const Row = enum(u32) { amharic = 1, line, default_layout, power_geez_layout, second_line, quit };
const rows = std.enums.values(Row);

/// Writes a row and what is in it. 0 is the menu itself.
fn menu(tray: *const Tray, out: *dbus.Writer, id: u32) void {
    out.structure();
    out.uint(id);
    if (std.enums.fromInt(Row, id)) |row| {
        tray.rowProperties(out, row);
        return out.end(out.array(4));
    }

    const properties = out.array(8);
    entry(out, "children-display", "submenu");
    out.end(properties);

    const children = out.array(1);
    for (rows) |row| {
        out.signature("(ia{sv}av)");
        tray.menu(out, @backingInt(row));
    }
    out.end(children);
}

fn rowProperties(tray: *const Tray, out: *dbus.Writer, row: Row) void {
    const properties = out.array(8);
    switch (row) {
        .amharic => {
            entry(out, "label", "Amharic");
            toggle(out, "checkmark", tray.state.on);
        },
        inline .default_layout, .power_geez_layout => |which| {
            const layout: Layout = if (which == .default_layout) .default else .power_geez;
            entry(out, "label", layout.title());
            toggle(out, "radio", tray.state.layout == layout);
        },
        .line, .second_line => entry(out, "type", "separator"),
        .quit => entry(out, "label", "Quit Qelem"),
    }
    out.end(properties);
}

fn toggle(out: *dbus.Writer, kind: []const u8, on: bool) void {
    entry(out, "toggle-type", kind);
    out.structure();
    out.string("toggle-state");
    out.signature("i");
    out.uint(@intFromBool(on));
}

fn entry(out: *dbus.Writer, key: []const u8, value: []const u8) void {
    out.structure();
    out.string(key);
    stringValue(out, value);
}

fn busAddress(buf: []u8) dbus.Error![]const u8 {
    if (std.c.getenv("DBUS_SESSION_BUS_ADDRESS")) |address| return std.mem.span(address);
    const dir = std.c.getenv("XDG_RUNTIME_DIR") orelse return error.BadAddress;
    return std.fmt.bufPrint(buf, "unix:path={s}/bus", .{dir}) catch error.BadAddress;
}

/// Looks where the desktop looks for icons.
fn iconsInstalled() bool {
    if (std.c.getenv("XDG_DATA_HOME")) |home| {
        if (hasIcon(std.mem.span(home), "")) return true;
    } else if (std.c.getenv("HOME")) |home| {
        if (hasIcon(std.mem.span(home), "/.local/share")) return true;
    }
    const dirs = if (std.c.getenv("XDG_DATA_DIRS")) |dirs| std.mem.span(dirs) else "/usr/local/share:/usr/share";
    var each = std.mem.tokenizeScalar(u8, dirs, ':');
    while (each.next()) |dir| if (hasIcon(dir, "")) return true;
    return false;
}

fn hasIcon(dir: []const u8, below: []const u8) bool {
    var buf: [1024]u8 = undefined;
    const path = std.fmt.bufPrintSentinel(&buf, "{s}{s}/icons/hicolor/symbolic/apps/qelem-amharic-symbolic.svg", .{ dir, below }, 0) catch return false;
    return std.c.access(path, std.c.R_OK) == 0;
}

test "the pictures fit in a message" {
    var tray: Tray = undefined;
    tray.state = .{ .on = true, .layout = .default };
    tray.installed = false;
    var body: dbus.Writer = .{};
    for (propertiesOf(item_interface)) |name| {
        body.structure();
        body.string(@tagName(name));
        tray.property(&body, name);
    }
    // The rest is for the head of the message.
    try std.testing.expect(body.len + 1024 < body.bytes.len);
}
