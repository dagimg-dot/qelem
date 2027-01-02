//! The typing engine: keys in, Amharic out. It knows nothing of Wayland.
const std = @import("std");
const text = @import("text.zig");

pub const Text = text.Text;
pub const Layout = @import("layout.zig").Layout;
const caps_lock = @import("layout.zig").caps_lock;

/// Holds the keys of the one letter that can still change.
pub const Engine = struct {
    layout: Layout = .default,
    keys: [text.max_keys]u8 = undefined,
    len: u8 = 0,

    pub const Result = struct {
        /// Goes to the app now. May be empty.
        commit: Text = .{},
        /// The key isn't ours: pass it to the app, after `commit`.
        forward: bool = false,
    };

    /// The letter to show as unfinished. Empty when there is nothing to show.
    pub fn pending(engine: *const Engine) Text {
        if (engine.len == 0) return .{};
        // Only keys that `lookup` knows are ever kept.
        return engine.layout.lookup(engine.keys[0..engine.len]).?;
    }

    /// Takes a key as the character it types in English without Caps Lock, and
    /// whether that is on.
    pub fn press(engine: *Engine, char: u8, caps: bool) Result {
        if (!std.ascii.isAscii(char)) return .{ .commit = engine.finish(), .forward = true };
        const key = if (caps and engine.layout.usesCapsLock()) char | caps_lock else char;
        if (engine.add(key)) return .{};

        const commit = engine.finishBefore(key);
        return .{ .commit = commit, .forward = !engine.add(key) };
    }

    /// Takes back one key. False if there was nothing to take back, and the
    /// app should delete instead.
    pub fn backspace(engine: *Engine) bool {
        const before = engine.pending();
        // Some keys change nothing, like the `a` in `lWa`. Skip those.
        while (engine.len > 0) {
            engine.len -= 1;
            const now = engine.pending();
            if (!std.mem.eql(u8, before.slice(), now.slice())) return true;
        }
        return false;
    }

    /// Finishes the letter, for keys that aren't characters. Returns what goes
    /// to the app.
    pub fn finish(engine: *Engine) Text {
        defer engine.reset();
        return engine.pending();
    }

    /// Forgets the letter.
    pub fn reset(engine: *Engine) void {
        engine.len = 0;
    }

    /// Adds the key to the letter if they still form one thing together.
    fn add(engine: *Engine, key: u8) bool {
        if (engine.len == engine.keys.len) return false;
        engine.keys[engine.len] = key;
        if (engine.layout.lookup(engine.keys[0 .. engine.len + 1]) == null) return false;
        engine.len += 1;
        return true;
    }

    /// Like `finish`, but the next key decides about a dot or a comma: they
    /// stay as they are inside 3.5, 1,000 and ዓ.ም.
    fn finishBefore(engine: *Engine, next: u8) Text {
        const mark = if (engine.len == 1) engine.keys[0] else 0;
        const letter = engine.finish();
        return if (engine.layout.staysPlain(mark, next)) .from(&.{mark & ~caps_lock}) else letter;
    }
};

/// Types `keys` into `writer`, as an app would end up with them. In a layout
/// that uses Caps Lock, `|` stands for that key.
pub fn typeAll(layout: Layout, keys: []const u8, writer: *std.Io.Writer) std.Io.Writer.Error!void {
    var engine: Engine = .{ .layout = layout };
    var caps = false;
    for (keys) |key| {
        if (key == '|' and layout.usesCapsLock()) {
            caps = !caps;
            continue;
        }

        const result = engine.press(key, caps);
        try writer.writeAll(result.commit.slice());
        if (result.forward) try writer.writeByte(key);
    }
    try writer.writeAll(engine.finish().slice());
}

test {
    _ = text;
    _ = @import("layout.zig");
    _ = @import("tests.zig");
}
