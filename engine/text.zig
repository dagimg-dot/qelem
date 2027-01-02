//! What every layout types with: a piece of text, and Ge'ez numerals.
const std = @import("std");

/// The longest run of keys that types one thing: a backtick and 8 digits.
pub const max_keys = 9;

/// A short piece of UTF-8, held by value.
pub const Text = struct {
    /// Fits the longest numeral: four pairs of digits, each up to two digits and a unit.
    buf: [4 * 3 * 3]u8 = undefined,
    len: u8 = 0,

    pub fn from(bytes: []const u8) Text {
        var text: Text = .{};
        text.append(bytes);
        return text;
    }

    pub fn slice(text: *const Text) []const u8 {
        return text.buf[0..text.len];
    }

    pub fn append(text: *Text, bytes: []const u8) void {
        @memcpy(text.buf[text.len..][0..bytes.len], bytes);
        text.len += @intCast(bytes.len);
    }

    pub fn appendLetter(text: *Text, letter: u21) void {
        // Every letter here is in the Ethiopic block, so it always encodes.
        text.len += std.unicode.utf8Encode(letter, text.buf[text.len..]) catch unreachable;
    }
};

/// The wa letters of a consonant.
pub const Wa = union(enum) {
    none,
    /// One letter, as in ሏ.
    one: u21,
    /// Five letters from here on, as in ቈ ቊ ቋ ቌ ቍ.
    five: u21,
};

/// Ge'ez numerals: ፳፻፲፰ for 2018. Digits go in pairs, and each pair but the
/// last is followed by ፻ or ፼ in turn. The 1 before ፻ isn't written, nor is
/// a leading 1 before ፼.
pub fn numeral(digits: []const u8) ?Text {
    if (digits.len > max_keys - 1 or digits[0] == '0') return null;
    // parseInt would also take 1_000.
    for (digits) |digit| if (!std.ascii.isDigit(digit)) return null;
    const value = std.fmt.parseInt(u32, digits, 10) catch unreachable;

    var text: Text = .{};
    var place: u32 = 4;
    while (place > 0) {
        place -= 1;
        const pair = value / std.math.pow(u32, 100, place) % 100;
        const leading = text.len == 0;
        if (pair == 0 and (leading or place % 2 == 1)) continue;

        const hundreds = place % 2 == 1;
        const silent_one = pair == 1 and (hundreds or (leading and place > 0));
        if (!silent_one) {
            if (pair >= 10) text.appendLetter('፲' + @as(u21, @intCast(pair / 10 - 1)));
            if (pair % 10 > 0) text.appendLetter('፩' + @as(u21, @intCast(pair % 10 - 1)));
        }

        if (hundreds) text.appendLetter('፻') else if (place > 0) text.appendLetter('፼');
    }

    return text;
}

test "numerals" {
    for ([_][2][]const u8{
        .{ "1", "፩" },
        .{ "10", "፲" },
        .{ "18", "፲፰" },
        .{ "100", "፻" },
        .{ "101", "፻፩" },
        .{ "1000", "፲፻" },
        .{ "2018", "፳፻፲፰" },
        .{ "10000", "፼" },
        .{ "20000", "፪፼" },
        .{ "100000", "፲፼" },
        .{ "1000000", "፻፼" },
        .{ "1010000", "፻፩፼" },
        .{ "7654321", "፯፻፷፭፼፵፫፻፳፩" },
        .{ "99999999", "፺፱፻፺፱፼፺፱፻፺፱" },
    }) |case| {
        const text = numeral(case[0]).?;
        try std.testing.expectEqualStrings(case[1], text.slice());
    }

    try std.testing.expect(numeral("0") == null);
    try std.testing.expect(numeral("123456789") == null);
    try std.testing.expect(numeral("1a") == null);
    try std.testing.expect(numeral("1_0") == null);
}
