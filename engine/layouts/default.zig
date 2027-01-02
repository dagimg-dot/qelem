//! Qelem's own layout. The base is m17n's am-sera. `differs` in tests.zig lists
//! where Qelem leaves it on purpose.
const std = @import("std");
const numeral = @import("../text.zig").numeral;
const Text = @import("../text.zig").Text;
const Wa = @import("../text.zig").Wa;

/// A consonant. Its seven forms follow `first` in Unicode.
const Family = struct {
    /// Every way to type the consonant.
    keys: []const []const u8,
    first: u21,
    wa: Wa,
};

const families = [_]Family{
    .{ .keys = &.{"h"}, .first = 'ሀ', .wa = .{ .five = 'ኈ' } },
    .{ .keys = &.{ "l", "L" }, .first = 'ለ', .wa = .{ .one = 'ሏ' } },
    .{ .keys = &.{"H"}, .first = 'ሐ', .wa = .{ .one = 'ሗ' } },
    .{ .keys = &.{ "m", "M" }, .first = 'መ', .wa = .{ .one = 'ሟ' } },
    .{ .keys = &.{ "ss", "`s" }, .first = 'ሠ', .wa = .{ .one = 'ሧ' } },
    .{ .keys = &.{ "r", "R" }, .first = 'ረ', .wa = .{ .one = 'ሯ' } },
    .{ .keys = &.{"s"}, .first = 'ሰ', .wa = .{ .one = 'ሷ' } },
    .{ .keys = &.{ "x", "X" }, .first = 'ሸ', .wa = .{ .one = 'ሿ' } },
    .{ .keys = &.{ "q", "Q" }, .first = 'ቀ', .wa = .{ .five = 'ቈ' } },
    .{ .keys = &.{ "b", "B" }, .first = 'በ', .wa = .{ .one = 'ቧ' } },
    .{ .keys = &.{ "v", "V" }, .first = 'ቨ', .wa = .{ .one = 'ቯ' } },
    .{ .keys = &.{"t"}, .first = 'ተ', .wa = .{ .one = 'ቷ' } },
    .{ .keys = &.{"c"}, .first = 'ቸ', .wa = .{ .one = 'ቿ' } },
    .{ .keys = &.{ "hh", "`h" }, .first = 'ኀ', .wa = .{ .five = 'ኈ' } },
    .{ .keys = &.{"n"}, .first = 'ነ', .wa = .{ .one = 'ኗ' } },
    .{ .keys = &.{"N"}, .first = 'ኘ', .wa = .{ .one = 'ኟ' } },
    .{ .keys = &.{"k"}, .first = 'ከ', .wa = .{ .five = 'ኰ' } },
    .{ .keys = &.{"K"}, .first = 'ኸ', .wa = .{ .five = 'ዀ' } },
    .{ .keys = &.{ "w", "W" }, .first = 'ወ', .wa = .none },
    .{ .keys = &.{"z"}, .first = 'ዘ', .wa = .{ .one = 'ዟ' } },
    .{ .keys = &.{"Z"}, .first = 'ዠ', .wa = .{ .one = 'ዧ' } },
    .{ .keys = &.{ "y", "Y" }, .first = 'የ', .wa = .none },
    .{ .keys = &.{ "d", "D" }, .first = 'ደ', .wa = .{ .one = 'ዷ' } },
    .{ .keys = &.{ "j", "J" }, .first = 'ጀ', .wa = .{ .one = 'ጇ' } },
    .{ .keys = &.{ "g", "G" }, .first = 'ገ', .wa = .{ .five = 'ጐ' } },
    .{ .keys = &.{"T"}, .first = 'ጠ', .wa = .{ .one = 'ጧ' } },
    .{ .keys = &.{"C"}, .first = 'ጨ', .wa = .{ .one = 'ጯ' } },
    .{ .keys = &.{"P"}, .first = 'ጰ', .wa = .{ .one = 'ጷ' } },
    .{ .keys = &.{"S"}, .first = 'ጸ', .wa = .{ .one = 'ጿ' } },
    .{ .keys = &.{ "SS", "`S" }, .first = 'ፀ', .wa = .{ .one = 'ጿ' } },
    .{ .keys = &.{ "f", "F" }, .first = 'ፈ', .wa = .{ .one = 'ፏ' } },
    .{ .keys = &.{"p"}, .first = 'ፐ', .wa = .{ .one = 'ፗ' } },
};

/// What follows the consonant's keys, and which form that is.
const forms = std.StaticStringMap(u3).initComptime(.{
    .{ "e", 0 },
    .{ "u", 1 },
    .{ "i", 2 },
    .{ "a", 3 },
    .{ "E", 4 },
    .{ "ee", 4 },
    .{ "ie", 4 },
    .{ "", 5 },
    .{ "o", 6 },
});

/// The same for the wa letters. Families with one of them only have the fourth form.
const wa_forms = std.StaticStringMap(u3).initComptime(.{
    .{ "We", 0 },
    .{ "Wi", 2 },
    .{ "W", 3 },
    .{ "Wa", 3 },
    .{ "ua", 3 },
    .{ "WE", 4 },
    .{ "Wee", 4 },
    .{ "Wu", 5 },
    .{ "W'", 5 },
});

/// Everything that isn't a consonant with a vowel.
const others = std.StaticStringMap([]const u8).initComptime(.{
    // Vowels on their own.
    .{ "a", "አ" },
    .{ "u", "ኡ" },
    .{ "U", "ኡ" },
    .{ "i", "ኢ" },
    .{ "A", "ኣ" },
    .{ "E", "ኤ" },
    .{ "ie", "ኤ" },
    .{ "e", "እ" },
    .{ "I", "እ" },
    .{ "o", "ኦ" },
    .{ "O", "ኦ" },
    .{ "ea", "ኧ" },
    .{ "ae", "ዐ" },
    .{ "aaa", "ዐ" },
    .{ "uu", "ዑ" },
    .{ "UU", "ዑ" },
    .{ "ii", "ዒ" },
    .{ "aa", "ዓ" },
    .{ "AA", "ዓ" },
    .{ "EE", "ዔ" },
    .{ "ee", "ዕ" },
    .{ "II", "ዕ" },
    .{ "oo", "ዖ" },
    .{ "OO", "ዖ" },
    .{ "`e", "ዐ" },
    .{ "`u", "ዑ" },
    .{ "`U", "ዑ" },
    .{ "`i", "ዒ" },
    .{ "`a", "ዓ" },
    .{ "`A", "ዓ" },
    .{ "`E", "ዔ" },
    .{ "`ee", "ዔ" },
    .{ "`I", "ዕ" },
    .{ "`o", "ዖ" },
    .{ "`O", "ዖ" },

    // ጎ and ጐ are easily confused, so are ኮ and ኰ.
    .{ "goo", "ጐ" },
    .{ "koo", "ኰ" },

    .{ "mY", "ፙ" },
    .{ "mYa", "ፙ" },
    .{ "rY", "ፘ" },
    .{ "rYa", "ፘ" },
    .{ "fY", "ፚ" },
    .{ "fYa", "ፚ" },
    .{ "MY", "ፙ" },
    .{ "MYa", "ፙ" },
    .{ "RY", "ፘ" },
    .{ "RYa", "ፘ" },
    .{ "FY", "ፚ" },
    .{ "FYa", "ፚ" },

    // Finishes the letter before it and shows nothing itself.
    .{ "'", "" },
    .{ "''", "'" },

    .{ "`", "`" },
    .{ ".", "።" },
    .{ ".'", "." },
    .{ "..", ".." },
    .{ "...", "..." },
    .{ ",", "፣" },
    .{ ",,", "," },
    .{ ";", "፤" },
    .{ ";;", ";" },
    .{ ":", ":" },
    .{ "::", "።" },
    .{ ":-", "፦" },
    .{ "`:", "፡" },
    .{ "-", "-" },
    .{ "-:", "፥" },
    .{ "?", "?" },
    .{ "??", "፧" },
    .{ "???", "???" },
    .{ "`?", "፧" },
    .{ "*", "*" },
    .{ "**", "፨" },
});

/// See `Layout.lookup`.
pub fn lookup(keys: []const u8) ?Text {
    if (others.get(keys)) |text| return .from(text);
    if (keys.len > 1 and keys[0] == '`') if (numeral(keys[1..])) |text| return text;

    for (families) |family| {
        for (family.keys) |consonant| {
            if (!std.mem.startsWith(u8, keys, consonant)) continue;
            const vowel = keys[consonant.len..];
            var text: Text = .{};

            // `lua` is ሏ, but ሏ is hardly ever followed by ዓ: this is ሉዓላዊ.
            if (family.wa != .none and std.mem.eql(u8, vowel, "uaa")) {
                text.appendLetter(family.first + 1);
                text.appendLetter('ዓ');
                return text;
            }

            text.appendLetter(form(family, vowel) orelse continue);
            return text;
        }
    }

    return null;
}

/// See `Layout.staysPlain`.
pub fn staysPlain(mark: u8, next: u8) bool {
    return switch (mark) {
        '.' => std.ascii.isAlphanumeric(next),
        ',' => std.ascii.isDigit(next),
        else => false,
    };
}

fn form(family: Family, vowel: []const u8) ?u21 {
    if (forms.get(vowel)) |n| return family.first + n;

    const n = wa_forms.get(vowel) orelse return null;
    return switch (family.wa) {
        .none => null,
        .one => |letter| if (n == 3) letter else null,
        .five => |first| first + n,
    };
}

test "no keys are listed twice" {
    for (families, 0..) |family, i| for (family.keys) |keys| {
        try std.testing.expect(!others.has(keys));
        for (families[i + 1 ..]) |other| for (other.keys) |other_keys| {
            try std.testing.expect(!std.mem.eql(u8, keys, other_keys));
        };
    };
}
