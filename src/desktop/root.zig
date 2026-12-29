//! Finds the way into this desktop and stays there. Each way is a folder that
//! feeds a `Session` and does what it answers. The files next to this one are for more than one of them.
const std = @import("std");
const wayland = @import("wayland/root.zig");

pub const Control = @import("Control.zig");

pub const Error = Control.Error || wayland.Error;

/// The desktop started Qelem, or the user did at login.
pub fn run() Error!void {
    return wayland.run(try .listen());
}

test {
    _ = wayland;
}
