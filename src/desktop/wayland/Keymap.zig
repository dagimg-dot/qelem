//! What each key types in the layout the user has chosen, through libxkbcommon.
const std = @import("std");
const Key = @import("session").Key;

const Keymap = @This();

map: *Map,
state: *State,

const Context = opaque {};
const Map = opaque {};
const State = opaque {};

extern fn xkb_context_new(flags: c_int) ?*Context;
extern fn xkb_context_unref(c: *Context) void;
extern fn xkb_keymap_new_from_buffer(c: *Context, text: [*]const u8, len: usize, format: c_int, flags: c_int) ?*Map;
extern fn xkb_keymap_unref(m: *Map) void;
extern fn xkb_keymap_key_repeats(m: *Map, key: u32) c_int;
extern fn xkb_state_new(m: *Map) ?*State;
extern fn xkb_state_unref(s: *State) void;
extern fn xkb_state_update_mask(s: *State, depressed: u32, latched: u32, locked: u32, group0: u32, group1: u32, group: u32) c_int;
extern fn xkb_state_key_get_one_sym(s: *State, key: u32) u32;
extern fn xkb_state_mod_name_is_active(s: *State, name: [*:0]const u8, kind: c_int) c_int;

const TEXT_V1 = 1;
const EFFECTIVE = 1 << 3;

/// Null if the keymap can't be read. Leaves `fd` open.
pub fn read(fd: i32, size: u32) ?Keymap {
    if (size < 2) return null;
    const mem = std.c.mmap(null, size, .{ .READ = true }, .{ .TYPE = .PRIVATE }, fd, 0);
    if (mem == std.c.MAP_FAILED) return null;
    defer _ = std.c.munmap(@alignCast(mem), size);

    const context = xkb_context_new(0) orelse return null;
    defer xkb_context_unref(context);

    // The size counts the zero at the end.
    const map = xkb_keymap_new_from_buffer(context, @ptrCast(mem), size - 1, TEXT_V1, 0) orelse return null;
    const state = xkb_state_new(map) orelse {
        xkb_keymap_unref(map);
        return null;
    };
    return .{ .map = map, .state = state };
}

pub fn free(keymap: Keymap) void {
    xkb_state_unref(keymap.state);
    xkb_keymap_unref(keymap.map);
}

pub fn setModifiers(keymap: Keymap, depressed: u32, latched: u32, locked: u32, group: u32) void {
    _ = xkb_state_update_mask(keymap.state, depressed, latched, locked, 0, 0, group);
}

/// `code` is the evdev code. XKB counts from 8.
pub fn key(keymap: Keymap, code: u32) Key {
    return .fromKeysym(xkb_state_key_get_one_sym(keymap.state, code + 8), keymap.active("Lock"));
}

/// Whether Ctrl, Alt or Super is held.
pub fn shortcut(keymap: Keymap) bool {
    return keymap.active("Control") or keymap.active("Mod1") or keymap.active("Mod4");
}

pub fn repeats(keymap: Keymap, code: u32) bool {
    return xkb_keymap_key_repeats(keymap.map, code + 8) == 1;
}

fn active(keymap: Keymap, modifier: [*:0]const u8) bool {
    return xkb_state_mod_name_is_active(keymap.state, modifier, EFFECTIVE) == 1;
}
