//! input-method-v1: KDE Plasma. KWin starts Qelem itself, once it is chosen in
//! System Settings under Virtual Keyboard, and only then offers this protocol.
//!
//! Wayfire can have it too, but loses keys when the focus moves and has no way
//! to give the keyboard back. Its input-method-v2 is fine.
//!
//! Each text field comes with a "context": an object that takes the letters,
//! gives out the grab and passes keys on.
const std = @import("std");
const Session = @import("session").Session;
const Text = @import("session").Text;
const wl = @import("../wl.zig");
const Keyboard = @import("Keyboard.zig");

const V1 = @This();

keyboard: Keyboard,
/// Whether the user wants Amharic.
on: bool = false,

context: ?*wl.Proxy = null,
grab: ?*wl.Proxy = null,
/// The compositor wants its latest number back.
serial: u32 = 0,
secret: bool = false,

pub fn init(v1: *V1, input_method: *wl.Proxy) void {
    v1.* = .{ .keyboard = .{ .out = .{ .v1 = v1 } } };
    wl.listen(input_method, &input_method_listener, v1);
}

pub fn toggle(v1: *V1) void {
    v1.on = !v1.on;
    if (v1.context == null) return;
    if (v1.on) return v1.enter();
    if (v1.keyboard.mode != .typing) return;

    v1.keyboard.finishLetter();
    v1.keyboard.mode = .pass;
}

pub fn wakeAt(v1: *const V1) ?i64 {
    return v1.keyboard.repeat.at;
}

/// Whether the user has the keyboard, as if Qelem weren't there.
pub fn isAway(v1: *const V1) bool {
    return !v1.on and v1.grab == null;
}

/// KDE runs only the one that is chosen.
pub fn isBlocked(_: *const V1) bool {
    return false;
}

/// Runs after everything the compositor had to say.
pub fn update(v1: *V1, now: i64) void {
    v1.keyboard.flush();
    v1.keyboard.tick(now);
    if (v1.keyboard.useless or (!v1.on and !v1.keyboard.anyDown())) v1.freeGrab();
}

fn enter(v1: *V1) void {
    v1.keyboard.session.focus(v1.secret);
    v1.keyboard.mode = .typing;
    if (v1.grab != null) return;
    v1.grab = wl.input_context.grabKeyboard(v1.context.?);
    v1.keyboard.listen(v1.grab.?);
}

fn freeGrab(v1: *V1) void {
    wl.keyboard.release(v1.grab orelse return);
    v1.grab = null;
    v1.keyboard.reset();
}

// What the keyboard sends.

pub fn sendKey(v1: *V1, time: u32, code: u32, is_down: bool) void {
    if (v1.context) |context| wl.input_context.key(context, v1.serial, time, code, is_down);
}

pub fn sendModifiers(v1: *V1, held: Keyboard.Modifiers) void {
    if (v1.context) |context| wl.input_context.modifiers(context, v1.serial, held.depressed, held.latched, held.locked, held.group);
}

pub fn show(v1: *V1, reaction: Session.Reaction) void {
    const context = v1.context orelse return;
    var buf: [@sizeOf(Text) + 1]u8 = undefined;
    if (reaction.commit.len > 0) wl.input_context.commitString(context, v1.serial, wl.string(&buf, reaction.commit.slice()));
    // The compositor keeps this letter, and types it by itself if the user
    // clicks elsewhere. So it has to hear when there is none any more.
    wl.input_context.preeditCursor(context, reaction.pending.len);
    wl.input_context.preeditString(context, v1.serial, wl.string(&buf, reaction.pending.slice()));
}

// What the compositor says about text fields.

const input_method_listener: wl.input_method_v1.Listener = .{ .activate = onActivate, .deactivate = onDeactivate };

const context_listener: wl.input_context.Listener = .{
    .surrounding_text = onSurroundingText,
    .reset = onReset,
    .content_type = onContentType,
    .invoke_action = onInvokeAction,
    .commit_state = onCommitState,
    .preferred_language = onPreferredLanguage,
};

fn self(data: ?*anyopaque) *V1 {
    return @ptrCast(@alignCast(data));
}

fn onActivate(data: ?*anyopaque, _: *wl.Proxy, context: *wl.Proxy) callconv(.c) void {
    const v1 = self(data);
    v1.leaveContext();
    v1.context = context;
    v1.secret = false;
    wl.listen(context, &context_listener, v1);
    if (v1.on) v1.enter();
}

fn onDeactivate(data: ?*anyopaque, _: *wl.Proxy, context: *wl.Proxy) callconv(.c) void {
    const v1 = self(data);
    if (v1.context == context) v1.leaveContext() else wl.input_context.free(context);
}

/// The compositor ends the grab together with the context, and takes care of
/// the keys that are still down.
fn leaveContext(v1: *V1) void {
    v1.keyboard.flush();
    v1.freeGrab();
    if (v1.context) |context| wl.input_context.free(context);
    v1.context = null;
}

/// Another field in the same window, or the letter was already typed for us.
fn onReset(data: ?*anyopaque, _: *wl.Proxy) callconv(.c) void {
    const v1 = self(data);
    v1.keyboard.flush();
    v1.keyboard.session.blur();
}

fn onContentType(data: ?*anyopaque, _: *wl.Proxy, hint: u32, purpose: u32) callconv(.c) void {
    const v1 = self(data);
    const hidden_text = 0x40;
    const sensitive_data = 0x80;
    const password = 8;
    const secret = hint & (hidden_text | sensitive_data) != 0 or purpose == password;
    if (secret == v1.secret) return;
    v1.keyboard.flush();
    v1.secret = secret;
    v1.keyboard.session.focus(secret);
}

fn onCommitState(data: ?*anyopaque, _: *wl.Proxy, serial: u32) callconv(.c) void {
    self(data).serial = serial;
}

fn onSurroundingText(_: ?*anyopaque, _: *wl.Proxy, _: [*:0]const u8, _: u32, _: u32) callconv(.c) void {}
fn onInvokeAction(_: ?*anyopaque, _: *wl.Proxy, _: u32, _: u32) callconv(.c) void {}
fn onPreferredLanguage(_: ?*anyopaque, _: *wl.Proxy, _: [*:0]const u8) callconv(.c) void {}
