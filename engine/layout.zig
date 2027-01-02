//! The ways of typing that the user can pick from. Each has its own table in
//! `layouts/`. Another one needs a file there, a name here, a command in
//! Control.zig, a row in Tray.zig, and an entry in packaging/qelem.xml for GNOME
//! and X11.
const std = @import("std");
const Text = @import("text.zig").Text;
const default = @import("layouts/default.zig");
const power_geez = @import("layouts/power_geez.zig");

/// How a layout that uses Caps Lock sees it: `s` with it on is `s | caps_lock`,
/// not `S`.
pub const caps_lock: u8 = 0x80;

pub const Layout = enum(u8) {
    default,
    power_geez,

    /// What `keys` type together, or null if they don't form one thing.
    pub fn lookup(layout: Layout, keys: []const u8) ?Text {
        return switch (layout) {
            inline else => |which| table(which).lookup(keys),
        };
    }

    /// Whether `mark` is typed as it is because of the key after it, as the dot
    /// in 3.5.
    pub fn staysPlain(layout: Layout, mark: u8, next: u8) bool {
        return switch (layout) {
            inline else => |which| table(which).staysPlain(mark, next),
        };
    }

    /// Whether Caps Lock gives other letters. Where it doesn't, a forgotten
    /// Caps Lock does no harm.
    pub fn usesCapsLock(layout: Layout) bool {
        return layout == .power_geez;
    }

    fn table(comptime layout: Layout) type {
        return switch (layout) {
            .default => default,
            .power_geez => power_geez,
        };
    }

    /// As the user types it in a command.
    pub fn name(layout: Layout) []const u8 {
        return switch (layout) {
            .default => "default",
            .power_geez => "power-geez",
        };
    }

    pub fn named(wanted: []const u8) ?Layout {
        for (std.enums.values(Layout)) |layout| if (std.mem.eql(u8, layout.name(), wanted)) return layout;
        return null;
    }

    /// As menus show it. Also in packaging/qelem.xml.
    pub fn title(layout: Layout) []const u8 {
        return switch (layout) {
            .default => "Qelem (default)",
            .power_geez => "Qelem (Power Ge'ez)",
        };
    }
};

test {
    _ = default;
    _ = power_geez;
}
