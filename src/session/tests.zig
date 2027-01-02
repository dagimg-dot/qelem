const std = @import("std");
const root = @import("root.zig");
const Session = root.Session;
const Key = root.Key;
const Layout = root.Layout;

/// An app and a desktop that follow the rules, to see what ends up on screen.
const App = struct {
    session: Session = .{},
    text: [256]u8 = undefined,
    len: usize = 0,
    /// The letter shown as unfinished.
    shown: root.Text = .{},
    keys_down: usize = 0,

    fn tap(app: *App, key: Key, shortcut: bool) void {
        // Any code will do, as long as it's the same down and up.
        const code: u32 = if (key == .char) key.char.key else 0x200;
        app.obey(key, app.session.press(code, key, shortcut));
        if (app.session.release(code)) app.keys_down -= 1;
    }

    fn obey(app: *App, key: Key, reaction: Session.Reaction) void {
        if (reaction.changed) {
            app.write(reaction.commit.slice());
            app.shown = reaction.pending;
        }
        if (!reaction.forward) return;
        app.keys_down += 1;
        switch (key) {
            .char => |char| app.write(&.{char.key}),
            .backspace => {
                while (app.len > 0) {
                    app.len -= 1;
                    // The first byte of a letter is the last to go.
                    if (app.text[app.len] & 0xc0 != 0x80) break;
                }
            },
            .modifier => {},
            .other => app.write("\n"),
        }
    }

    fn write(app: *App, bytes: []const u8) void {
        @memcpy(app.text[app.len..][0..bytes.len], bytes);
        app.len += bytes.len;
    }

    fn typeKeys(app: *App, keys: []const u8) void {
        for (keys) |char| app.tap(.{ .char = .{ .key = char } }, false);
    }

    fn expect(app: *App, text: []const u8, shown: []const u8) !void {
        try std.testing.expectEqualStrings(text, app.text[0..app.len]);
        try std.testing.expectEqualStrings(shown, app.shown.slice());
        try std.testing.expectEqual(0, app.keys_down);
    }
};

test "typing" {
    var app: App = .{};
    app.typeKeys("selam");
    try app.expect("ሰላ", "ም");
    app.typeKeys(" ");
    try app.expect("ሰላም ", "");
}

test "enter comes after the letter" {
    var app: App = .{};
    app.typeKeys("l");
    app.tap(.other, false);
    try app.expect("ል\n", "");
}

test "shift doesn't finish a letter" {
    var app: App = .{};
    app.typeKeys("l");
    app.tap(.modifier, false);
    try app.expect("", "ል");
    app.typeKeys("E");
    try app.expect("", "ሌ");
}

test "a shortcut finishes the letter and isn't typed in Amharic" {
    var app: App = .{};
    app.typeKeys("l");
    const reaction = app.session.press('c', .{ .char = .{ .key = 'c' } }, true);
    try std.testing.expectEqualStrings("ል", reaction.commit.slice());
    try std.testing.expect(reaction.forward);
    try std.testing.expect(app.session.release('c'));
}

test "holding backspace goes from the pending letter into the text" {
    var app: App = .{};
    app.typeKeys("sela");
    try app.expect("ሰ", "ላ");

    for ([_][2][]const u8{ .{ "ሰ", "ል" }, .{ "ሰ", "" }, .{ "", "" } }) |step| {
        app.tap(.backspace, false);
        try app.expect(step[0], step[1]);
    }

    // The app saw the last press, so it has to see the key come up.
    app.typeKeys("l");
    _ = app.session.press(14, .backspace, false);
    try std.testing.expect(app.session.press(14, .backspace, false).forward);
    try std.testing.expect(app.session.release(14));
}

test "passwords reach the app untouched" {
    var app: App = .{};
    app.session.focus(true);
    app.typeKeys("selam'");
    try app.expect("selam'", "");
}

test "a letter doesn't follow the focus" {
    var app: App = .{};
    app.typeKeys("l");
    app.session.blur();
    app.session.focus(false);
    app.shown = .{};
    app.typeKeys("a ");
    try app.expect("አ ", "");
}

test "switching off finishes the letter" {
    var app: App = .{};
    app.typeKeys("l");
    app.obey(.other, app.session.finish());
    try app.expect("ል", "");
    try std.testing.expect(!app.session.finish().changed);
}

test "keys that were down before stay the app's" {
    var session: Session = .{};
    try std.testing.expect(session.release(125));
    try std.testing.expect(session.release(0xffff));
}

test "nothing is sent when nothing changed" {
    var session: Session = .{};
    _ = session.press('l', .{ .char = .{ .key = 'l' } }, false);
    _ = session.press('W', .{ .char = .{ .key = 'W' } }, false);
    try std.testing.expect(!session.press('a', .{ .char = .{ .key = 'a' } }, false).changed);
}

test "changing the layout finishes the letter" {
    var app: App = .{};
    app.typeKeys("l");
    app.obey(.modifier, app.session.setLayout(.power_geez));
    app.typeKeys("l");
    try app.expect("ል", "ለ");

    // Choosing the same one again changes nothing.
    try std.testing.expect(!app.session.setLayout(.power_geez).changed);
    app.typeKeys("a");
    try app.expect("ል", "ላ");
}

test "Caps Lock is for the layout that uses it" {
    for ([_]struct { Layout, []const u8 }{ .{ .default, "ስ" }, .{ .power_geez, "ሸ" } }) |case| {
        const layout, const shown = case;
        var app: App = .{};
        _ = app.session.setLayout(layout);
        app.tap(.fromKeysym('S', true), false);
        // Turning it off again doesn't finish the letter.
        app.tap(.modifier, false);
        try std.testing.expectEqualStrings(shown, app.shown.slice());
    }
}

test "digits on the number pad keep signs plain too" {
    const pad_3 = 0xffb3;
    for ([_]struct { Layout, u8, []const u8 }{
        .{ .default, ',', "1,3" },
        .{ .power_geez, ',', "1,3" },
        .{ .power_geez, ':', "1:3" },
        .{ .power_geez, '-', "1-3" },
    }) |case| {
        const layout, const sign, const wanted = case;
        // Caps Lock makes numerals of the other digits only.
        for ([_]bool{ false, true }) |caps| {
            var app: App = .{};
            _ = app.session.setLayout(layout);
            app.typeKeys(&.{ '1', sign });
            app.tap(.fromKeysym(pad_3, caps), false);
            try app.expect(wanted, "");
        }
    }
}
