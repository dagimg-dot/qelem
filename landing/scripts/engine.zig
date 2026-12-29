//! Qelem's typing engine for the browser: keys in, Amharic out. The page runs
//! the same code as the keyboard, so the two can't drift apart.
const std = @import("std");
const Engine = @import("engine").Engine;

/// The page writes the keys here.
var keys: [2048]u8 = undefined;
/// No key types more than one letter by itself, and a letter is 3 bytes. The
/// longest numeral has 9 keys and 36 bytes.
var text: [keys.len * 4 + 64]u8 = undefined;
var unfinished: usize = 0;

export fn keysAt() [*]u8 {
    return &keys;
}

export fn textAt() [*]const u8 {
    return &text;
}

/// Types the first `len` keys. Returns how long the text is, in bytes.
export fn run(len: usize) usize {
    var writer: std.Io.Writer = .fixed(&text);
    var engine: Engine = .{};

    for (keys[0..@min(len, keys.len)]) |key| {
        const result = engine.press(key);
        writer.writeAll(result.commit.slice()) catch unreachable;
        if (result.forward) writer.writeByte(key) catch unreachable;
    }

    const last = engine.pending();
    unfinished = last.len;
    writer.writeAll(last.slice()) catch unreachable;
    return writer.end;
}

/// How many bytes at the end can still change.
export fn pendingLen() usize {
    return unfinished;
}
