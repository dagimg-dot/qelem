//! Qelem's typing engine for the browser: keys in, Amharic out. The page runs
//! the same code as the keyboard, so the two can't drift apart.
const std = @import("std");
const Engine = @import("engine").Engine;
const Layout = @import("engine").Layout;

/// The page writes the keys here.
var keys: [2048]u8 = undefined;
/// No key types more than one letter by itself, and a letter is 3 bytes. The
/// longest numeral has 9 keys and 36 bytes.
var text: [keys.len * 4 + 64]u8 = undefined;
var unfinished: usize = 0;
/// The keyboard of the typing page. It keeps the letter between two keys.
var live: Engine = .{};

export fn keysAt() [*]u8 {
    return &keys;
}

export fn textAt() [*]const u8 {
    return &text;
}

/// Types the first `len` keys. Returns how long the text is, in bytes. In a
/// layout that uses Caps Lock, `|` stands for that key.
export fn run(len: usize, layout: Layout) usize {
    var writer: std.Io.Writer = .fixed(&text);
    var engine: Engine = .{ .layout = layout };
    var caps = false;

    for (keys[0..@min(len, keys.len)]) |key| {
        if (key == '|' and layout.usesCapsLock()) caps = !caps else pressInto(&engine, key, caps, &writer);
    }
    return writePending(&engine, &writer);
}

/// Changes the layout of the live keyboard, and forgets its letter.
export fn setLayout(layout: Layout) void {
    live = .{ .layout = layout };
}

/// Types one key on the live keyboard. Returns how long the text is that takes
/// the place of the unfinished letter.
export fn press(key: u8, caps: bool) usize {
    return pressOnce(&live, key, caps);
}

/// What `press` would do, without doing it.
export fn peek(key: u8, caps: bool) usize {
    var copy = live;
    return pressOnce(&copy, key, caps);
}

/// Takes back one key. False if the page should delete instead.
export fn backspace() bool {
    const took = live.backspace();
    var writer: std.Io.Writer = .fixed(&text);
    _ = writePending(&live, &writer);
    return took;
}

export fn reset() void {
    live.reset();
}

/// How many keys the unfinished letter of the live keyboard has.
export fn heldLen() usize {
    return live.len;
}

fn pressOnce(engine: *Engine, key: u8, caps: bool) usize {
    var writer: std.Io.Writer = .fixed(&text);
    pressInto(engine, key, caps, &writer);
    return writePending(engine, &writer);
}

fn pressInto(engine: *Engine, key: u8, caps: bool, writer: *std.Io.Writer) void {
    const result = engine.press(key, caps);
    writer.writeAll(result.commit.slice()) catch unreachable;
    if (result.forward) writer.writeByte(key) catch unreachable;
}

fn writePending(engine: *const Engine, writer: *std.Io.Writer) usize {
    const last = engine.pending();
    unfinished = last.len;
    writer.writeAll(last.slice()) catch unreachable;
    return writer.end;
}

/// How many bytes at the end can still change.
export fn pendingLen() usize {
    return unfinished;
}
