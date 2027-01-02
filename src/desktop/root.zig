//! Finds the way into this desktop and stays there. Each way is a folder that
//! feeds a `Session` and does what it answers. `sign` shows which language is
//! on. The files next to this one are for more than one of them.
const std = @import("std");
const ibus = @import("ibus/root.zig");
const wayland = @import("wayland/root.zig");

pub const Control = @import("Control.zig");
pub const choice = @import("choice.zig");
pub const diagnose = @import("diagnose.zig");

pub const Error = Control.Error || wayland.Error || ibus.Error;

/// The desktop started Qelem, or the user did at login.
pub fn run() Error!void {
    return wayland.run(try .listen());
}

/// IBus started Qelem.
pub fn runIBus() Error!noreturn {
    return ibus.run();
}

test {
    _ = ibus;
    _ = wayland;
    _ = choice;
    _ = diagnose;
    _ = @import("sign/root.zig");
}
