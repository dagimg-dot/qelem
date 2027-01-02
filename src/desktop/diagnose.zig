//! `qelem diagnose`: finds what keeps Amharic from working and says what to do
//! about it. It only looks. Asking for the keyboard to see if that works could
//! take it from the program that has it.
const std = @import("std");
const Control = @import("Control.zig");
const ibus = @import("ibus/root.zig");
const wayland = @import("wayland/root.zig");

const Io = std.Io;

pub const Facts = struct {
    /// What the user calls it. Null if there is none.
    desktop: ?[]const u8 = null,
    way: Way = .none,
    keyboard: Keyboard = .not_running,
    /// Another keyboard program.
    rival: ?[]const u8 = null,
    /// These send apps to another keyboard program.
    gtk_module: []const u8 = "",
    qt_module: []const u8 = "",
    /// Sends old X11 apps to a keyboard program.
    x_modifiers: []const u8 = "",
    /// Whether KDE's settings name Qelem.
    kde_chose: bool = false,
    ibus_knows: bool = false,
    ibus_runs: bool = false,
    /// Whether the user added Qelem to GNOME's input sources, or to IBus's own
    /// list on X11. Null if there is no telling.
    added: ?bool = null,

    /// How keyboards get into this desktop.
    pub const Way = enum {
        none,
        wayland,
        kde,
        /// Through IBus, which GNOME starts and sets up.
        gnome,
        /// Through IBus, which the user's login has to start and set up.
        x11,

        fn usesIBus(way: Way) bool {
            return way == .gnome or way == .x11;
        }
    };
    pub const Keyboard = enum { off, on, blocked, not_running, no_answer, no_runtime_dir };
};

pub const Report = struct {
    out: *Io.Writer,
    colours: bool = false,
    problems: u32 = 0,

    fn line(report: *Report, colour: []const u8, mark: []const u8, comptime format: []const u8, args: anytype) Io.Writer.Error!void {
        if (report.colours) try report.out.writeAll(colour);
        try report.out.print("{s: <9}", .{mark});
        if (report.colours) try report.out.writeAll("\x1b[0m");
        try report.out.print(format ++ "\n", args);
    }

    fn ok(report: *Report, comptime format: []const u8, args: anytype) Io.Writer.Error!void {
        try report.line("\x1b[32m", "ok", format, args);
    }

    fn note(report: *Report, comptime format: []const u8, args: anytype) Io.Writer.Error!void {
        try report.line("\x1b[33m", "note", format, args);
    }

    fn problem(report: *Report, comptime format: []const u8, args: anytype, fix: []const u8) Io.Writer.Error!void {
        report.problems += 1;
        try report.line("\x1b[31m", "problem", format, args);
        try report.out.print("{s: <9}{s}\n", .{ "", fix });
    }
};

/// Looks around and reports. Returns how many problems there are.
pub fn run(init: std.process.Init, out: *Io.Writer, colours: bool) Io.Writer.Error!u32 {
    var report: Report = .{ .out = out, .colours = colours };
    try judge(gather(init), &report);
    return report.problems;
}

pub fn judge(facts: Facts, report: *Report) Io.Writer.Error!void {
    const desktop = facts.desktop orelse
        return report.problem("There is no desktop here.", .{}, "Run this in a terminal on your desktop, not over SSH.");

    switch (facts.way) {
        .none => return report.problem("{s} doesn't let Qelem in.", .{desktop}, if (std.mem.eql(u8, desktop, "Wayfire"))
            "Set enable_input_method_v2 = true under [workarounds] in wayfire.ini."
        else
            "It needs input-method-v2, as niri, Sway, Hyprland and COSMIC have."),
        .wayland => try report.ok("{s} lets Qelem in.", .{desktop}),
        .kde => if (facts.kde_chose or isRunning(facts.keyboard))
            try report.ok("{s} is set to use Qelem.", .{desktop})
        else
            try report.problem("{s} isn't set to use Qelem.", .{desktop}, "Choose Qelem in System Settings > Virtual Keyboard."),
        .gnome, .x11 => try judgeIBus(facts, desktop, report),
    }

    if (!facts.way.usesIBus()) try judgeKeyboard(facts, report);
    try judgeModules(facts, report);

    if (report.problems > 0) return;
    try report.out.writeAll("\nNo problems found.");
    if (!facts.way.usesIBus()) try report.out.writeAll(" If nothing happens when you switch, check that a key is\nbound to: qelem toggle");
    try report.out.writeAll("\n");
}

fn isRunning(keyboard: Facts.Keyboard) bool {
    return switch (keyboard) {
        .off, .on, .blocked, .no_answer => true,
        .not_running, .no_runtime_dir => false,
    };
}

fn judgeKeyboard(facts: Facts, report: *Report) Io.Writer.Error!void {
    const kde = facts.way == .kde;
    switch (facts.keyboard) {
        .off => try report.ok("Qelem is running, and types English now.", .{}),
        .on => return report.ok("Qelem is running, and types Amharic now.", .{}),
        .blocked => return report.problem(
            "{s} has the keyboard, so Qelem can't type.",
            .{facts.rival orelse "Another program"},
            "Stop it. Qelem takes over within a second.",
        ),
        .not_running => if (!kde)
            try report.problem("Qelem isn't running.", .{}, "Run: systemctl --user enable --now qelem")
        else if (facts.kde_chose)
            try report.problem("Qelem isn't running, though KDE is set to start it.", .{}, "Log out and in."),
        .no_answer => try report.problem("Qelem is running, but doesn't answer.", .{}, if (kde) "Log out and in." else "Run: systemctl --user restart qelem"),
        .no_runtime_dir => try report.problem("XDG_RUNTIME_DIR isn't set, and Qelem needs it.", .{}, "Your login sets it. Log out and in, and don't use sudo for this."),
    }

    // KDE runs only the one that is chosen.
    if (kde) return;
    const rival = facts.rival orelse return report.ok("No other keyboard program is running.", .{});
    if (std.mem.eql(u8, rival, "ibus-daemon"))
        try report.note("ibus-daemon is running too. If Amharic doesn't work, stop it.", .{})
    else
        try report.problem("{s} is running too. A desktop takes one keyboard program at a time.", .{rival}, "Stop it, and keep it from starting when you log in.");
}

fn judgeIBus(facts: Facts, desktop: []const u8, report: *Report) Io.Writer.Error!void {
    if (facts.rival) |rival| if (!std.mem.eql(u8, rival, "ibus-daemon"))
        try report.problem("{s} is running in the place of IBus.", .{rival}, "Stop it, and keep it from starting when you log in.");

    if (facts.ibus_runs)
        try report.ok("{s} takes keyboards from IBus, and IBus is running.", .{desktop})
    else
        try report.problem("{s} takes keyboards from IBus, but IBus isn't running.", .{desktop}, if (facts.way == .x11)
            "Install the ibus package, put this line in ~/.xprofile, then log out and in:\n         ibus-daemon --daemonize --xim --replace"
        else
            "Log out and in. If that doesn't help, install the ibus package.");

    if (facts.ibus_knows)
        try report.ok("IBus knows Qelem.", .{})
    else
        try report.problem("IBus doesn't know Qelem.", .{}, "Run the installer again, then log out and in.");

    if (facts.added) |added| if (added)
        try report.ok("Qelem is one of your input sources. Super+Space switches.", .{})
    else if (facts.way == .x11)
        try report.problem("Qelem isn't one of your input methods.", .{}, "Run ibus-setup and add it under Input Method > Add > Amharic.")
    else
        try report.problem("Qelem isn't one of your input sources.", .{}, "Add it in Settings > Keyboard > Input Sources.");
}

fn judgeModules(facts: Facts, report: *Report) Io.Writer.Error!void {
    var in_the_way = false;
    for ([_][2][]const u8{ .{ "GTK", facts.gtk_module }, .{ "Qt", facts.qt_module } }, [_][]const u8{ "GTK_IM_MODULE", "QT_IM_MODULE" }) |module, variable| {
        const kit, const value = module;
        if (value.len == 0 or facts.way != .x11 and std.mem.eql(u8, value, "wayland")) continue;
        if (facts.way.usesIBus() and std.mem.eql(u8, value, "ibus")) continue;
        in_the_way = true;
        try report.problem("{s} is set to {s}, so {s} apps don't hear from Qelem.", .{ variable, value, kit }, if (facts.way == .x11)
            "Set it to ibus where you set it, such as ~/.xprofile, then log out and in."
        else
            "Remove it where you set it, such as /etc/environment, then log out and in.");
    }
    if (!in_the_way) try report.ok("No setting sends apps to another keyboard program.", .{});

    // Elsewhere apps find the keyboard by themselves. GTK does here too.
    if (facts.way != .x11) return;
    if (facts.qt_module.len == 0)
        try report.problem("QT_IM_MODULE isn't set, so Qt apps don't hear from Qelem.", .{}, "Put this line in ~/.xprofile, then log out and in:\n         export QT_IM_MODULE=ibus");
    if (!std.mem.eql(u8, facts.x_modifiers, "@im=ibus"))
        try report.note("Old X11 apps type only English. To change that, put this line in ~/.xprofile:\n         export XMODIFIERS=@im=ibus", .{});
}

fn gather(init: std.process.Init) Facts {
    const io = init.io;
    const env = init.environ_map;
    const arena = init.arena.allocator();

    var facts: Facts = .{
        .keyboard = if (Control.ask(.status)) |state| switch (state) {
            .off => .off,
            .on => .on,
            .blocked => .blocked,
        } else |err| switch (err) {
            error.NoRuntimeDir => .no_runtime_dir,
            error.NoAnswer => .no_answer,
            else => .not_running,
        },
        .rival = findRival(io, arena),
        .gtk_module = env.get("GTK_IM_MODULE") orelse "",
        .qt_module = env.get("QT_IM_MODULE") orelse "",
        .x_modifiers = env.get("XMODIFIERS") orelse "",
    };

    if (wayland.look(arena)) |look| {
        facts.desktop = nameOf(look.program);
        facts.way = if (look.takes_keyboards) .wayland else if (look.family == .kwin) .kde else if (std.mem.eql(u8, look.program, "gnome-shell")) .gnome else .none;
    } else |_| if (env.get("DISPLAY") != null) {
        // GNOME has the same settings on both.
        const gnome = std.mem.find(u8, env.get("XDG_CURRENT_DESKTOP") orelse "", "GNOME") != null;
        facts.desktop = if (gnome) "GNOME" else "X11";
        facts.way = if (gnome) .gnome else .x11;
    }

    switch (facts.way) {
        .none, .wayland => {},
        .kde => {
            const path = if (env.get("XDG_CONFIG_HOME")) |config|
                std.fmt.allocPrint(arena, "{s}/kwinrc", .{config})
            else
                std.fmt.allocPrint(arena, "{s}/.config/kwinrc", .{env.get("HOME") orelse ""});
            const settings = Io.Dir.cwd().readFileAlloc(io, path catch return facts, arena, .limited(1 << 20)) catch return facts;
            facts.kde_chose = std.mem.find(u8, settings, "/qelem.desktop") != null;
        },
        .gnome, .x11 => {
            facts.ibus_runs = ibus.isRunning();
            facts.ibus_knows = if (Io.Dir.accessAbsolute(io, "/usr/share/ibus/component/qelem.xml", .{})) true else |_| false;
            const schema, const key = if (facts.way == .gnome)
                .{ "org.gnome.desktop.input-sources", "sources" }
            else
                .{ "org.freedesktop.ibus.general", "preload-engines" };
            const sources = std.process.run(arena, io, .{ .argv = &.{ "gsettings", "get", schema, key } }) catch return facts;
            // Any layout will do, such as 'qelem-power-geez'.
            facts.added = std.mem.find(u8, sources.stdout, "'qelem") != null;
            // Cinnamon has a list of its own, so this one doesn't tell.
            const cinnamon = std.mem.find(u8, env.get("XDG_CURRENT_DESKTOP") orelse "", "Cinnamon") != null;
            if (cinnamon and !facts.added.?) facts.added = null;
        },
    }
    return facts;
}

/// The compositor's program, as people know it.
fn nameOf(program: []const u8) []const u8 {
    const names = [_][2][]const u8{
        .{ "kwin_wayland", "KDE Plasma" },
        .{ "gnome-shell", "GNOME" },
        .{ "cosmic-comp", "COSMIC" },
        .{ "sway", "Sway" },
        .{ "wayfire", "Wayfire" },
    };
    for (names) |name| if (std.mem.startsWith(u8, program, name[0])) return name[1];
    return if (program.len > 0) program else "This desktop";
}

/// Programs that take the same place as Qelem, the likeliest first.
const rivals = [_][]const u8{ "fcitx5", "fcitx", "kime-wayland", "squeekboard", "maliit-keyboard", "ibus-daemon" };

fn findRival(io: Io, arena: std.mem.Allocator) ?[]const u8 {
    var proc = Io.Dir.openDirAbsolute(io, "/proc", .{ .iterate = true }) catch return null;
    defer proc.close(io);

    var found: ?usize = null;
    var processes = proc.iterate();
    while (processes.next(io) catch null) |process| {
        if (!std.ascii.isDigit(process.name[0])) continue;
        const path = std.fmt.allocPrint(arena, "{s}/comm", .{process.name}) catch return null;
        var buf: [32]u8 = undefined;
        const name = std.mem.trimEnd(u8, proc.readFile(io, path, &buf) catch continue, "\n");
        for (rivals, 0..) |rival, i| {
            if (std.mem.eql(u8, name, rival)) found = @min(i, found orelse i);
        }
    }
    return rivals[found orelse return null];
}

fn expectReport(facts: Facts, problems: u32, wanted: []const []const u8) !void {
    var buf: [4096]u8 = undefined;
    var out: Io.Writer = .fixed(&buf);
    var report: Report = .{ .out = &out };
    try judge(facts, &report);

    errdefer std.debug.print("{s}\n", .{out.buffered()});
    try std.testing.expectEqual(problems, report.problems);
    for (wanted) |text| try std.testing.expect(std.mem.find(u8, out.buffered(), text) != null);
    try std.testing.expectEqual(problems == 0, std.mem.find(u8, out.buffered(), "No problems found.") != null);
}

test "all is well" {
    try expectReport(.{ .desktop = "niri", .way = .wayland, .keyboard = .off }, 0, &.{ "niri lets Qelem in", "types English now", "qelem toggle" });
    try expectReport(.{ .desktop = "KDE Plasma", .way = .kde, .keyboard = .on }, 0, &.{"types Amharic now"});
    try expectReport(.{ .desktop = "GNOME", .way = .gnome, .ibus_knows = true, .ibus_runs = true, .added = true, .gtk_module = "ibus", .rival = "ibus-daemon" }, 0, &.{"Super+Space"});
}

test "X11" {
    const well: Facts = .{ .desktop = "X11", .way = .x11, .ibus_knows = true, .ibus_runs = true, .added = true, .gtk_module = "ibus", .qt_module = "ibus", .x_modifiers = "@im=ibus", .rival = "ibus-daemon" };
    try expectReport(well, 0, &.{"Super+Space"});

    // A login that sets nothing up.
    try expectReport(.{ .desktop = "X11", .way = .x11, .ibus_knows = true, .added = false }, 3, &.{ "ibus-daemon --daemonize", "ibus-setup", "QT_IM_MODULE=ibus", "XMODIFIERS=@im=ibus" });

    var some = well;
    some.gtk_module = "";
    some.x_modifiers = "";
    some.added = null;
    try expectReport(some, 0, &.{"Old X11 apps"});
    some.gtk_module = "wayland";
    some.qt_module = "fcitx";
    try expectReport(some, 2, &.{ "GTK_IM_MODULE is set to wayland", "QT_IM_MODULE is set to fcitx", "Set it to ibus" });
}

test "no way in" {
    try expectReport(.{}, 1, &.{"no desktop"});
    try expectReport(.{ .desktop = "Wayfire" }, 1, &.{"enable_input_method_v2"});
    try expectReport(.{ .desktop = "weston" }, 1, &.{"input-method-v2"});
}

test "the keyboard is not there" {
    try expectReport(.{ .desktop = "niri", .way = .wayland }, 1, &.{"enable --now qelem"});
    try expectReport(.{ .desktop = "niri", .way = .wayland, .keyboard = .no_answer }, 1, &.{"restart qelem"});
    try expectReport(.{ .desktop = "KDE Plasma", .way = .kde }, 1, &.{"Virtual Keyboard"});
    try expectReport(.{ .desktop = "KDE Plasma", .way = .kde, .kde_chose = true }, 1, &.{"Log out and in"});
    try expectReport(.{ .desktop = "GNOME", .way = .gnome, .added = false }, 3, &.{ "IBus isn't running", "doesn't know Qelem", "Input Sources" });
}

test "another keyboard program" {
    try expectReport(.{ .desktop = "Sway", .way = .wayland, .keyboard = .blocked, .rival = "fcitx5" }, 1, &.{"fcitx5 has the keyboard"});
    try expectReport(.{ .desktop = "Sway", .way = .wayland, .keyboard = .blocked }, 1, &.{"Another program has the keyboard"});
    try expectReport(.{ .desktop = "Sway", .way = .wayland, .keyboard = .off, .rival = "fcitx5" }, 1, &.{"fcitx5 is running too"});
    // Qelem has the keyboard, so the other one does no harm.
    try expectReport(.{ .desktop = "Sway", .way = .wayland, .keyboard = .on, .rival = "fcitx5" }, 0, &.{});
    // IBus only takes the keyboard on some desktops if it is told to.
    try expectReport(.{ .desktop = "Sway", .way = .wayland, .keyboard = .off, .rival = "ibus-daemon" }, 0, &.{"note"});
    try expectReport(.{ .desktop = "GNOME", .way = .gnome, .ibus_knows = true, .ibus_runs = true, .rival = "fcitx5" }, 1, &.{"in the place of IBus"});
}

test "apps are sent elsewhere" {
    try expectReport(.{ .desktop = "niri", .way = .wayland, .keyboard = .off, .gtk_module = "fcitx", .qt_module = "ibus" }, 2, &.{ "GTK_IM_MODULE is set to fcitx", "QT_IM_MODULE is set to ibus" });
    try expectReport(.{ .desktop = "niri", .way = .wayland, .keyboard = .off, .gtk_module = "wayland" }, 0, &.{});
}
