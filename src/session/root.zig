//! One person typing into one text field at a time. This is where every desktop
//! meets: it hands over keys and focus, and does what the answer says. What the
//! keys mean is decided here, so Amharic behaves the same everywhere.
const std = @import("std");
const engine = @import("engine");

pub const Text = engine.Text;
pub const Layout = engine.Layout;
pub const Key = @import("key.zig").Key;

/// evdev codes go up to KEY_MAX.
const max_codes = 0x300;

pub const Session = struct {
    letter: engine.Engine = .{},
    /// A password, or anything else that must reach the app untouched.
    secret: bool = false,
    /// Keys the app hasn't seen go down, so it mustn't see them come up.
    kept: std.StaticBitSet(max_codes) = .empty,

    /// What the desktop does, in this order.
    pub const Reaction = struct {
        /// Finished text for the app.
        commit: Text = .{},
        /// The letter that can still change, to show in place of the last one.
        pending: Text = .{},
        /// Whether `commit` or `pending` has news. If not, send neither.
        changed: bool = false,
        /// Pass the key itself on to the app.
        forward: bool = false,
    };

    /// A text field got the focus, or its kind changed.
    pub fn focus(session: *Session, secret: bool) void {
        session.letter.reset();
        session.secret = secret;
    }

    /// The text field is gone, and an unfinished letter with it. It must never
    /// turn up in the next one.
    pub fn blur(session: *Session) void {
        session.letter.reset();
    }

    /// A key went down, or is repeating. `shortcut` is whether Ctrl, Alt or
    /// Super is held.
    pub fn press(session: *Session, code: u32, key: Key, shortcut: bool) Reaction {
        const reaction = session.react(key, shortcut);
        if (code < max_codes) session.kept.setValue(code, !reaction.forward);
        return reaction;
    }

    /// A key came up. Returns whether to pass that on to the app.
    pub fn release(session: *Session, code: u32) bool {
        if (code >= max_codes) return true;
        defer session.kept.unset(code);
        return !session.kept.isSet(code);
    }

    /// Finishes the letter without a key, for switching to English.
    pub fn finish(session: *Session) Reaction {
        const before = session.letter.pending();
        return .{ .commit = session.letter.finish(), .changed = before.len > 0 };
    }

    /// Finishes the letter, because its keys may mean something else now.
    pub fn setLayout(session: *Session, layout: Layout) Reaction {
        if (layout == session.letter.layout) return .{};
        defer session.letter.layout = layout;
        return session.finish();
    }

    fn react(session: *Session, key: Key, shortcut: bool) Reaction {
        // Holding Shift for the next key doesn't finish this letter.
        if (session.secret or key == .modifier) return .{ .forward = true, .pending = session.letter.pending() };

        if (key == .char and !shortcut) {
            const before = session.letter.pending();
            const result = session.letter.press(key.char.key, key.char.caps);
            const now = session.letter.pending();
            return .{
                .commit = result.commit,
                .pending = now,
                .changed = result.commit.len > 0 or !std.mem.eql(u8, before.slice(), now.slice()),
                .forward = result.forward,
            };
        }

        if (key == .backspace and !shortcut) {
            if (session.letter.backspace()) return .{ .pending = session.letter.pending(), .changed = true };
            return .{ .forward = true };
        }

        var reaction = session.finish();
        reaction.forward = true;
        return reaction;
    }
};

test {
    _ = @import("key.zig");
    _ = @import("tests.zig");
}
