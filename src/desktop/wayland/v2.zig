//! input-method-v2: niri, Sway, Hyprland, COSMIC and other small compositors.
//!
//! While a text field has the focus, every key comes here first (the "grab")
//! and what isn't Amharic goes back out through a virtual keyboard.
const std = @import("std");
const Session = @import("session").Session;
const Text = @import("session").Text;
const nowMs = @import("../clock.zig").nowMs;
const wl = @import("../wl.zig");
const Keyboard = @import("Keyboard.zig");
const compositor = @import("compositor.zig");

const log = std.log.scoped(.wayland);

const V2 = @This();

pub const Globals = struct {
    display: *wl.Display,
    seat: *wl.Proxy,
    input_methods: *wl.Proxy,
    virtual_keyboards: *wl.Proxy,
    family: compositor.Family,
};

globals: Globals,
keyboard: Keyboard,
/// Whether the user wants Amharic.
on: bool = false,
phase: Phase = .off,

/// Lives from switching on to switching off.
object: ?*wl.Proxy = null,
/// How often the compositor said `done`. It wants that number back.
serial: u32 = 0,
/// What the compositor has said since the last `done`.
next: Field = .{},
/// The field that has the focus.
field: Field = .{},
/// When to ask again, if another program was the input method.
retry_at: ?i64 = null,

grab: ?*wl.Proxy = null,
virtual_keyboard: ?*wl.Proxy = null,

const Phase = enum {
    /// No input method. Keys don't pass through here.
    off,
    /// On, but no text field has the focus. No grab.
    idle,
    /// Typing.
    active,
    /// Done typing. Waits until no key is down: the compositor would lose the
    /// release, and the key would repeat forever.
    drain,
    /// Asked the compositor to take the keyboard back, and waits until it has.
    /// Keys that were on their way here would be lost otherwise.
    leaving,
};

const Field = struct {
    active: bool = false,
    /// Another field took over, even if there was one before.
    fresh: bool = false,
    secret: bool = false,
};

pub fn init(v2: *V2, globals: Globals) void {
    v2.* = .{ .globals = globals, .keyboard = .{ .out = .{ .v2 = v2 } } };
}

pub fn toggle(v2: *V2) void {
    v2.on = !v2.on;
    if (v2.on) switch (v2.phase) {
        .off => v2.start(),
        .drain => if (v2.field.active) v2.enter(),
        .idle, .active, .leaving => {},
    } else if (v2.phase == .active) {
        v2.keyboard.finishLetter();
        v2.drain();
    }
}

/// When `update` has to run even if nothing happens.
pub fn wakeAt(v2: *const V2) ?i64 {
    const repeat_at = v2.keyboard.repeat.at orelse return v2.retry_at;
    return @min(repeat_at, v2.retry_at orelse return repeat_at);
}

/// Whether the user has the keyboard, as if Qelem weren't there.
pub fn isAway(v2: *const V2) bool {
    return v2.phase == .off;
}

/// Whether another program has the keyboard.
pub fn isBlocked(v2: *const V2) bool {
    return v2.on and v2.retry_at != null;
}

/// Runs after everything the compositor had to say. Letting go only here means
/// that going from one text field to the next keeps the keyboard.
pub fn update(v2: *V2, now: i64) void {
    v2.keyboard.flush();
    v2.keyboard.tick(now);

    if (v2.retry_at) |at| if (now >= at) {
        v2.retry_at = null;
        if (v2.on and v2.phase == .off) v2.start();
    };

    if (v2.phase == .drain and !v2.keyboard.anyDown()) v2.leave();
    if (v2.phase == .active and v2.keyboard.useless) v2.leave();
    if (v2.phase == .idle and !v2.on) v2.stop();
}

fn start(v2: *V2) void {
    v2.object = wl.input_method.get(v2.globals.input_methods, v2.globals.seat);
    wl.listen(v2.object.?, &input_method_listener, v2);
    v2.retry_at = null;
    v2.serial = 0;
    v2.next = .{};
    v2.field = .{};
    v2.phase = .idle;
}

fn stop(v2: *V2) void {
    if (v2.object) |object| wl.input_method.free(object);
    v2.object = null;
    v2.phase = .off;
}

/// A text field is ready for typing. Nothing may be sent to it yet: an empty
/// letter would replace what is selected.
fn enter(v2: *V2) void {
    v2.keyboard.session.focus(v2.field.secret);
    v2.keyboard.mode = .typing;
    v2.phase = .active;
    if (v2.grab != null) return;

    // The virtual keyboard waits for the keymap. If it came first, Sway's
    // relatives would take it for the user's keyboard and find no keymap on it.
    v2.grab = wl.input_method.grabKeyboard(v2.object.?);
    v2.keyboard.listenV2(v2.grab.?);
}

fn drain(v2: *V2) void {
    v2.keyboard.mode = .pass;
    v2.phase = .drain;
}

fn leave(v2: *V2) void {
    wl.keyboard_grab.release(v2.grab.?);
    v2.keyboard.mode = .leaving;
    v2.phase = .leaving;
    wl.listen(wl.callback.sync(v2.globals.display), &left_listener, v2);
}

/// The compositor has the keyboard back.
fn freeGrab(v2: *V2) void {
    if (v2.grab) |grab| wl.keyboard_grab.free(grab);
    if (v2.virtual_keyboard) |keyboard| wl.virtual_keyboard.free(keyboard);
    v2.grab = null;
    v2.virtual_keyboard = null;
    v2.keyboard.reset();
}

// What the keyboard sends.

pub fn sendKeymap(v2: *V2, format: u32, fd: i32, size: u32) void {
    const keyboard = v2.virtual_keyboard orelse wl.virtual_keyboard.get(v2.globals.virtual_keyboards, v2.globals.seat);
    v2.virtual_keyboard = keyboard;
    wl.virtual_keyboard.keymap(keyboard, format, fd, size);

    // COSMIC puts on the keymap of whoever presses a key, and forgets Caps Lock
    // each time. This says to stay with the user's own. Older versions ignore
    // it, and need the one above.
    const no_keymap = 0;
    if (v2.globals.family == .smithay) wl.virtual_keyboard.keymap(keyboard, no_keymap, fd, size);
}

pub fn sendKey(v2: *V2, time: u32, code: u32, is_down: bool) void {
    if (v2.virtual_keyboard) |keyboard| wl.virtual_keyboard.key(keyboard, time, code, is_down);
}

pub fn sendModifiers(v2: *V2, held: Keyboard.Modifiers) void {
    if (v2.virtual_keyboard) |keyboard| wl.virtual_keyboard.modifiers(keyboard, held.depressed, held.latched, held.locked, held.group);
}

pub fn show(v2: *V2, reaction: Session.Reaction) void {
    const object = v2.object orelse return;
    var buf: [@sizeOf(Text) + 1]u8 = undefined;

    // A `done` may be on its way right now, and then our serial is old. wlroots
    // throws the letter away for that, so it gets the next serials too. It takes
    // the one that fits: nothing else can happen between them, because they
    // arrive together.
    const tries: u32 = if (v2.globals.family == .wlroots) 4 else 1;
    for (0..tries) |ahead| {
        if (reaction.commit.len > 0) wl.input_method.commitString(object, wl.string(&buf, reaction.commit.slice()));
        // Leaving the letter out clears the old one. Sending "" would not.
        if (reaction.pending.len > 0) wl.input_method.setPreedit(object, wl.string(&buf, reaction.pending.slice()), reaction.pending.len);
        wl.input_method.commit(object, v2.serial +% @as(u32, @intCast(ahead)));
    }
}

// What the compositor says about text fields. It all counts from `done` on.

const input_method_listener: wl.input_method.Listener = .{
    .activate = onActivate,
    .deactivate = onDeactivate,
    .surrounding_text = onSurroundingText,
    .text_change_cause = onTextChangeCause,
    .content_type = onContentType,
    .done = onDone,
    .unavailable = onUnavailable,
};

fn self(data: ?*anyopaque) *V2 {
    return @ptrCast(@alignCast(data));
}

fn onActivate(data: ?*anyopaque, _: *wl.Proxy) callconv(.c) void {
    self(data).next = .{ .active = true, .fresh = true };
}

fn onDeactivate(data: ?*anyopaque, _: *wl.Proxy) callconv(.c) void {
    self(data).next = .{};
}

fn onSurroundingText(_: ?*anyopaque, _: *wl.Proxy, _: [*:0]const u8, _: u32, _: u32) callconv(.c) void {}
fn onTextChangeCause(_: ?*anyopaque, _: *wl.Proxy, _: u32) callconv(.c) void {}

fn onContentType(data: ?*anyopaque, _: *wl.Proxy, hint: u32, purpose: u32) callconv(.c) void {
    const hidden_text = 0x40;
    const sensitive_data = 0x80;
    const password = 8;
    const pin = 9;
    self(data).next.secret = hint & (hidden_text | sensitive_data) != 0 or purpose == password or purpose == pin;
}

fn onDone(data: ?*anyopaque, _: *wl.Proxy) callconv(.c) void {
    const v2 = self(data);
    // A field that is gone takes nothing more. Keys that came just before that
    // wait for the next one.
    const moved = !v2.next.active or v2.next.fresh;
    if (!moved) v2.keyboard.flush();
    v2.serial +%= 1;

    const before = v2.field;
    v2.field = v2.next;
    v2.next.fresh = false;

    if (!v2.field.active) {
        if (v2.phase != .active) return;
        v2.keyboard.session.blur();
        return v2.drain();
    }

    // If the keyboard is on its way back, `onLeft` asks for it again.
    if (!v2.on or v2.phase == .leaving) return;
    if (v2.field.fresh or before.secret != v2.field.secret) v2.enter();
}

fn onUnavailable(data: ?*anyopaque, _: *wl.Proxy) callconv(.c) void {
    const v2 = self(data);
    log.warn("another program is the input method, trying again every second", .{});
    v2.retry_at = nowMs() + 1000;
    v2.field = .{};
    v2.next = .{};
    const was_leaving = v2.phase == .leaving;
    v2.stop();
    // Up to 26.04, niri says this to the one that is typing when another one
    // comes, so the keyboard may be here.
    if (was_leaving) v2.phase = .leaving else if (v2.grab != null) v2.leave();
}

const left_listener: wl.callback.Listener = .{ .done = onLeft };

fn onLeft(data: ?*anyopaque, callback: *wl.Proxy, _: u32) callconv(.c) void {
    const v2 = self(data);
    wl.callback.free(callback);
    v2.keyboard.flush();
    const useless = v2.keyboard.useless;
    v2.freeGrab();
    v2.phase = if (v2.object == null) .off else .idle;
    if (v2.on and v2.field.active and !useless) v2.enter();
}
