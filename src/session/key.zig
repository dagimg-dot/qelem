const std = @import("std");

/// What a key means to Qelem. Every desktop can give a keysym, so that is what
/// it is made from.
pub const Key = union(enum) {
    /// A printable ASCII character, as it would be typed in English.
    char: u8,
    backspace,
    /// Shift, Ctrl and the like, which only change other keys.
    modifier,
    /// Enter, arrows and everything else.
    other,

    /// Caps Lock is undone: `s` and `S` are different letters here, and a
    /// forgotten Caps Lock would turn ሰ into ጸ.
    pub fn fromKeysym(sym: u32, caps_lock: bool) Key {
        return switch (sym) {
            ' '...'~' => {
                const char: u8 = @intCast(sym);
                if (!caps_lock or !std.ascii.isAlphabetic(char)) return .{ .char = char };
                return .{ .char = char ^ 0x20 };
            },
            // The number pad.
            0xffb0...0xffb9 => .{ .char = @intCast(sym - 0xffb0 + '0') },
            0xff08 => .backspace,
            0xfe01...0xfe13, // AltGr and the layout switches
            0xff14, // Scroll Lock
            0xff7e, // Mode_switch
            0xff7f, // Num Lock
            0xffe1...0xffee, // Shift to Hyper
            => .modifier,
            else => .other,
        };
    }
};

test "keysyms" {
    const eql = std.testing.expectEqual;
    try eql(Key{ .char = 'a' }, Key.fromKeysym('a', false));
    try eql(Key{ .char = 's' }, Key.fromKeysym('S', true));
    try eql(Key{ .char = 'S' }, Key.fromKeysym('s', true)); // Shift and Caps Lock
    try eql(Key{ .char = '.' }, Key.fromKeysym('.', true));
    try eql(Key{ .char = '9' }, Key.fromKeysym(0xffb9, false)); // number pad
    try eql(Key.backspace, Key.fromKeysym(0xff08, false));
    try eql(Key.modifier, Key.fromKeysym(0xffe1, false)); // Shift
    try eql(Key.modifier, Key.fromKeysym(0xffeb, false)); // Super
    try eql(Key.other, Key.fromKeysym(0xff0d, false)); // Enter
    try eql(Key.other, Key.fromKeysym(0xff8d, false)); // number pad Enter
    try eql(Key.other, Key.fromKeysym(0xffff, false)); // Delete
    try eql(Key.other, Key.fromKeysym(0xe9, false)); // é
}
