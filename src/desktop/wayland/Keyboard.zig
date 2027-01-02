//! A keyboard whose keys come here before they reach the app. Turns them into
//! what the shared `Session` decides, and passes the rest on. Both versions of
//! the protocol hand over keys in the same way, so this part is theirs in common.
const std = @import("std");
const Layout = @import("session").Layout;
const Session = @import("session").Session;
const nowMs = @import("../clock.zig").nowMs;
const wl = @import("../wl.zig");
const Keymap = @import("Keymap.zig");
const V1 = @import("v1.zig");
const V2 = @import("v2.zig");

const log = std.log.scoped(.wayland);

const Keyboard = @This();

out: Out,
session: Session = .{},
mode: Mode = .pass,
keymap: ?Keymap = null,
/// A key came without a keymap, so it can't be read or passed on. Holding on to
/// the keyboard would swallow everything that is typed.
useless: bool = false,
/// Keys the app has seen go down through us.
down: std.StaticBitSet(max_codes) = .empty,
repeat: Repeat = .{},

/// What the keyboard did since the last `flush`.
queue: [64]Event = undefined,
queued: usize = 0,
/// What is held, as of the event being handled.
held: Modifiers = .{},
/// What the compositor adds to the keys we send. Null if it was never told.
told: ?Modifiers = null,

const max_codes = 0x300;

/// Where keys and letters go. Each has `sendKey`, `sendModifiers`
/// and `show`.
pub const Out = union(enum) { v1: *V1, v2: *V2 };

pub const Mode = enum {
    /// Letters become Amharic.
    typing,
    /// Everything goes to the app untouched.
    pass,
    /// Like `pass`, but the compositor has the keyboard back. A key that was
    /// still on its way here goes out as one short tap, because nobody will
    /// tell us when it comes up.
    leaving,
};

pub const Modifiers = struct { depressed: u32 = 0, latched: u32 = 0, locked: u32 = 0, group: u32 = 0 };

const Event = union(enum) {
    key: struct { time: u32, code: u32, down: bool },
    modifiers: Modifiers,
};

/// The compositor doesn't repeat held keys for an input method.
const Repeat = struct {
    /// Keys a second, 0 for none.
    rate: i32 = 25,
    /// Milliseconds before the first repeat.
    delay: i32 = 600,

    code: u32 = 0,
    pressed_time: u32 = 0,
    pressed_at: i64 = 0,
    at: ?i64 = null,

    /// Apps that repeat keys themselves start over with every press. Coming
    /// just before their first repeat keeps them from ever starting.
    const head_start = 3;
};

pub fn listen(keyboard: *Keyboard, grab: *wl.Proxy) void {
    wl.listen(grab, &listener, keyboard);
}

/// The compositor has the keyboard back.
pub fn reset(keyboard: *Keyboard) void {
    if (keyboard.keymap) |keymap| keymap.free();
    // The speed and the layout belong to the user, not to this grab.
    keyboard.* = .{
        .out = keyboard.out,
        .session = .{ .letter = .{ .layout = keyboard.session.letter.layout } },
        .repeat = .{ .rate = keyboard.repeat.rate, .delay = keyboard.repeat.delay },
    };
}

/// Whether the app thinks a key is down that we have to bring up again.
pub fn anyDown(keyboard: *const Keyboard) bool {
    return keyboard.down.findFirstSet() != null;
}

pub fn finishLetter(keyboard: *Keyboard) void {
    keyboard.show(keyboard.session.finish());
}

pub fn setLayout(keyboard: *Keyboard, layout: Layout) void {
    keyboard.show(keyboard.session.setLayout(layout));
}

/// Presses the held key again if it's time.
pub fn tick(keyboard: *Keyboard, now: i64) void {
    const repeat = &keyboard.repeat;
    if (now < repeat.at orelse return) return;
    repeat.at = now + @max(1, @divTrunc(1000, repeat.rate));
    keyboard.press(repeat.code, repeat.pressed_time +% @as(u32, @intCast(now - repeat.pressed_at)));
}

/// Handles the keys that came in. They wait for each other because a key that
/// was handled late has to go out with what was held when it was pressed. With
/// a very quick Shift+Tab, or a paste from another program, that has changed.
pub fn flush(keyboard: *Keyboard) void {
    if (keyboard.queued == 0) return;

    // Other compositors keep separate modifiers for our virtual keyboard, and an
    // app sees Shift only if we send it. Smithay adds what is held right now.
    const shared_modifiers = switch (keyboard.out) {
        .v1 => false,
        .v2 => |v2| v2.globals.family == .smithay,
    };
    if (shared_modifiers) {
        keyboard.told = keyboard.held;
        for (keyboard.queue[0..keyboard.queued]) |event| if (event == .modifiers) {
            keyboard.told = event.modifiers;
        };
    }

    for (keyboard.queue[0..keyboard.queued]) |event| switch (event) {
        .key => |key| keyboard.handleKey(key.time, key.code, key.down),
        .modifiers => |modifiers| {
            keyboard.held = modifiers;
            if (keyboard.keymap) |keymap| keymap.setModifiers(modifiers.depressed, modifiers.latched, modifiers.locked, modifiers.group);
        },
    };
    keyboard.queued = 0;
    keyboard.tellModifiers();
}

fn enqueue(keyboard: *Keyboard, event: Event) void {
    if (keyboard.queued == keyboard.queue.len) keyboard.flush();
    keyboard.queue[keyboard.queued] = event;
    keyboard.queued += 1;
}

fn handleKey(keyboard: *Keyboard, time: u32, code: u32, is_down: bool) void {
    // The keymap may come as late as the first key, but not later.
    if (keyboard.keymap == null) {
        if (is_down and !keyboard.useless) log.err("keys come without a keymap, letting go of the keyboard", .{});
        keyboard.useless = keyboard.useless or is_down;
        return;
    }

    const repeat = &keyboard.repeat;
    if (!is_down) {
        if (repeat.code == code) repeat.at = null;
        return keyboard.release(code, time);
    }

    keyboard.press(code, time);
    if (keyboard.mode == .leaving) return keyboard.release(code, time);

    if (repeat.rate <= 0 or !keyboard.keymap.?.repeats(code)) return;
    const now = nowMs();
    repeat.code = code;
    repeat.pressed_time = time;
    repeat.pressed_at = now;
    repeat.at = now + @max(1, repeat.delay - Repeat.head_start);
}

/// A key went down, or repeats.
fn press(keyboard: *Keyboard, code: u32, time: u32) void {
    var forward = true;
    if (keyboard.mode == .typing) {
        const keymap = keyboard.keymap.?;
        const reaction = keyboard.session.press(code, keymap.key(code), keymap.shortcut());
        keyboard.show(reaction);
        forward = reaction.forward;
    }
    if (!forward) return;

    // To the app a repeat is the key going up and down again.
    if (code < max_codes and keyboard.down.isSet(code)) keyboard.sendKey(time, code, false);
    keyboard.sendKey(time, code, true);
}

fn release(keyboard: *Keyboard, code: u32, time: u32) void {
    const forward = keyboard.session.release(code);
    if (forward or (code < max_codes and keyboard.down.isSet(code))) keyboard.sendKey(time, code, false);
}

fn sendKey(keyboard: *Keyboard, time: u32, code: u32, is_down: bool) void {
    keyboard.tellModifiers();
    switch (keyboard.out) {
        inline else => |out| out.sendKey(time, code, is_down),
    }
    if (code < max_codes) keyboard.down.setValue(code, is_down);
}

fn tellModifiers(keyboard: *Keyboard) void {
    if (keyboard.keymap == null or std.meta.eql(keyboard.told, keyboard.held)) return;
    switch (keyboard.out) {
        inline else => |out| out.sendModifiers(keyboard.held),
    }
    keyboard.told = keyboard.held;
}

fn show(keyboard: *Keyboard, reaction: Session.Reaction) void {
    if (!reaction.changed) return;
    switch (keyboard.out) {
        inline else => |out| out.show(reaction),
    }
}

// Both grabs say the same things, but only one is a real keyboard with a focus.

const listener: wl.keyboard.Listener = .{
    .keymap = onKeymap,
    .enter = onEnter,
    .leave = onLeave,
    .key = onKey,
    .modifiers = onModifiers,
    .repeat_info = onRepeatInfo,
};

/// input-method-v2 left out `enter` and `leave`.
const v2_listener: wl.keyboard_grab.Listener = .{
    .keymap = onKeymap,
    .key = onKey,
    .modifiers = onModifiers,
    .repeat_info = onRepeatInfo,
};

pub fn listenV2(keyboard: *Keyboard, grab: *wl.Proxy) void {
    wl.listen(grab, &v2_listener, keyboard);
}

fn self(data: ?*anyopaque) *Keyboard {
    return @ptrCast(@alignCast(data));
}

fn onKeymap(data: ?*anyopaque, _: *wl.Proxy, format: u32, fd: i32, size: u32) callconv(.c) void {
    const keyboard = self(data);
    defer _ = std.c.close(fd);
    keyboard.flush();

    const keymap = Keymap.read(fd, size) orelse return log.err("can't read the keymap", .{});
    if (keyboard.keymap) |old| old.free();
    keyboard.keymap = keymap;
    // The same keymap, so that codes mean the same on the way out.
    switch (keyboard.out) {
        .v1 => {},
        .v2 => |v2| v2.sendKeymap(format, fd, size),
    }
}

fn onEnter(_: ?*anyopaque, _: *wl.Proxy, _: u32, _: ?*wl.Proxy, _: *anyopaque) callconv(.c) void {}
fn onLeave(_: ?*anyopaque, _: *wl.Proxy, _: u32, _: ?*wl.Proxy) callconv(.c) void {}

fn onKey(data: ?*anyopaque, _: *wl.Proxy, _: u32, time: u32, code: u32, state: u32) callconv(.c) void {
    self(data).enqueue(.{ .key = .{ .time = time, .code = code, .down = state != 0 } });
}

fn onModifiers(data: ?*anyopaque, _: *wl.Proxy, _: u32, depressed: u32, latched: u32, locked: u32, group: u32) callconv(.c) void {
    self(data).enqueue(.{ .modifiers = .{ .depressed = depressed, .latched = latched, .locked = locked, .group = group } });
}

fn onRepeatInfo(data: ?*anyopaque, _: *wl.Proxy, rate: i32, delay: i32) callconv(.c) void {
    const repeat = &self(data).repeat;
    repeat.rate = rate;
    repeat.delay = delay;
    // A key may be held right now.
    if (rate <= 0) repeat.at = null;
}

test "turning repeat off stops the key that is held" {
    // Nothing is sent, so there is nobody to send it to.
    var keyboard: Keyboard = .{ .out = undefined, .repeat = .{ .at = 0 } };
    onRepeatInfo(&keyboard, undefined, 0, 600);
    keyboard.tick(1);
    try std.testing.expectEqual(null, keyboard.repeat.at);
}

test "the layout stays when the compositor takes the keyboard back" {
    var keyboard: Keyboard = .{ .out = undefined };
    keyboard.setLayout(.power_geez);
    keyboard.reset();
    try std.testing.expectEqual(.power_geez, keyboard.session.letter.layout);
}
