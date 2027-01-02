//! Power Ge'ez, as the Windows program of that name types. A consonant alone is
//! the first form, and Caps Lock gives a second set of letters.
const std = @import("std");
const numeral = @import("../text.zig").numeral;
const max_keys = @import("../text.zig").max_keys;
const Text = @import("../text.zig").Text;
const Wa = @import("../text.zig").Wa;
const caps_lock = @import("../layout.zig").caps_lock;

/// A consonant. Its seven forms follow `first` in Unicode.
const Letter = struct {
    key: u8,
    first: u21,
    /// What the key gives with Caps Lock on, if that is another letter.
    caps: ?u21 = null,
    wa: Wa = .none,
};

const letters = [_]Letter{
    .{ .key = 'h', .first = 'ሀ', .caps = 'ኀ', .wa = .{ .five = 'ኈ' } },
    .{ .key = 'l', .first = 'ለ', .wa = .{ .one = 'ሏ' } },
    .{ .key = 'H', .first = 'ሐ', .caps = 'ኸ' },
    .{ .key = 'm', .first = 'መ', .wa = .{ .one = 'ሟ' } },
    .{ .key = 'S', .first = 'ሠ' },
    .{ .key = 'r', .first = 'ረ', .wa = .{ .one = 'ሯ' } },
    .{ .key = 's', .first = 'ሰ', .caps = 'ሸ', .wa = .{ .one = 'ሷ' } },
    .{ .key = 'q', .first = 'ቀ', .wa = .{ .five = 'ቈ' } },
    .{ .key = 'Q', .first = 'ቐ' },
    .{ .key = 'b', .first = 'በ', .wa = .{ .one = 'ቧ' } },
    .{ .key = 'v', .first = 'ቨ', .wa = .{ .one = 'ቯ' } },
    .{ .key = 't', .first = 'ተ', .caps = 'ጸ', .wa = .{ .one = 'ቷ' } },
    .{ .key = 'c', .first = 'ቸ', .wa = .{ .one = 'ቿ' } },
    .{ .key = 'n', .first = 'ነ', .wa = .{ .one = 'ኗ' } },
    .{ .key = 'N', .first = 'ኘ', .wa = .{ .one = 'ኟ' } },
    .{ .key = 'x', .first = 'አ' },
    .{ .key = 'k', .first = 'ከ', .wa = .{ .five = 'ኰ' } },
    .{ .key = 'w', .first = 'ወ' },
    .{ .key = 'X', .first = 'ዐ' },
    .{ .key = 'z', .first = 'ዘ', .wa = .{ .one = 'ዟ' } },
    .{ .key = 'Z', .first = 'ዠ', .wa = .{ .one = 'ዧ' } },
    .{ .key = 'Y', .first = 'የ' },
    .{ .key = 'd', .first = 'ደ', .wa = .{ .one = 'ዷ' } },
    .{ .key = 'j', .first = 'ጀ', .wa = .{ .one = 'ጇ' } },
    .{ .key = 'g', .first = 'ገ', .wa = .{ .five = 'ጐ' } },
    .{ .key = 'T', .first = 'ጠ', .caps = 'ፀ', .wa = .{ .one = 'ጧ' } },
    .{ .key = 'C', .first = 'ጨ', .wa = .{ .one = 'ጯ' } },
    .{ .key = 'P', .first = 'ጰ' },
    .{ .key = 'f', .first = 'ፈ', .wa = .{ .one = 'ፏ' } },
    .{ .key = 'p', .first = 'ፐ' },
};

/// See `Layout.lookup`.
pub fn lookup(keys: []const u8) ?Text {
    var buf: [max_keys]u8 = undefined;
    const plain = buf[0..keys.len];
    for (plain, keys) |*to, key| to.* = key & ~caps_lock;

    // Not in the original, which has no key for ፩ to ፲.
    if (plain[0] == '`') return if (keys.len == 1) .from("`") else numeral(plain[1..]);
    // The original types two ፡ that only look like it.
    if (std.mem.eql(u8, plain, "::")) return .from("።");

    if (keys.len == 1) {
        if (sign(plain[0], hasCaps(keys[0]))) |text| return .from(text);
        // Vowels are typed on አ. Alone they do nothing.
        if (vowel(plain[0]) != null) return .{};
    }

    const letter = find(plain[0]) orelse return null;
    const first = if (hasCaps(keys[0])) letter.caps orelse letter.first else letter.first;
    var text: Text = .{};
    if (keys.len == 1) {
        text.appendLetter(first);
        return text;
    }
    if (keys.len == 2) if (vowel(plain[1])) |n| {
        text.appendLetter(first + n);
        return text;
    };

    // What is left takes Caps Lock: `lwa` is ሏ, `shwa` ሿ and `tswa` ጿ.
    if (!hasCaps(keys[1])) return null;
    const goes_on = switch (std.ascii.toLower(plain[1])) {
        'w' => letter.wa != .none,
        'h' => plain[1] == 'h' and first == 'ሸ',
        's' => plain[1] == 's' and first == 'ጸ',
        else => false,
    };
    if (!goes_on) return null;

    const after = plain[1..];
    if (first == 'ሸ' and std.ascii.eqlIgnoreCase(after, "hwa")) return .from("ሿ");
    if (first == 'ጸ' and std.ascii.eqlIgnoreCase(after, "swa")) return .from("ጿ");
    if (after.len == 2 and std.ascii.toLower(after[0]) == 'w') if (waForm(letter.wa, after[1])) |one| {
        text.appendLetter(one);
        return text;
    };

    // It may still become one letter. Until then these are two.
    const rest = lookup(keys[1..]) orelse return null;
    text.appendLetter(first);
    text.append(rest.slice());
    return text;
}

fn hasCaps(key: u8) bool {
    return key & caps_lock != 0;
}

/// Shift changes nothing for a key that has no letter of its own there.
fn find(key: u8) ?Letter {
    for ([_]u8{ key, std.ascii.toLower(key) }) |wanted| {
        for (letters) |letter| if (letter.key == wanted) return letter;
    }
    return null;
}

/// Which form of the consonant before it a vowel makes.
fn vowel(key: u8) ?u3 {
    return switch (key) {
        'u', 'U' => 1,
        'i', 'I' => 2,
        'a', 'A' => 3,
        'y' => 4, // `Y` is የ.
        'e', 'E' => 5,
        'o', 'O' => 6,
        else => null,
    };
}

fn waForm(wa: Wa, key: u8) ?u21 {
    const n: u21 = switch (std.ascii.toLower(key)) {
        'o' => 0,
        'i' => 2,
        'a' => 3,
        'e' => 4,
        'u' => 5,
        else => return null,
    };
    return switch (wa) {
        .none => null,
        .one => |letter| if (n == 3) letter else null,
        .five => |first| first + n,
    };
}

/// Punctuation, and the numerals that Caps Lock gives.
fn sign(key: u8, caps: bool) ?[]const u8 {
    return switch (key) {
        ':' => "፡",
        ',' => "፣",
        ';' => "፤",
        '-' => "፦",
        '.' => "፥",
        '<' => "«",
        '>' => "»",
        '@' => "ኧ",
        '0'...'9' => if (!caps) null else switch (key) {
            '0' => "፼",
            '1' => "፻",
            '2' => "፳",
            '3' => "፴",
            '4' => "፵",
            '5' => "፶",
            '6' => "፷",
            '7' => "፸",
            '8' => "፹",
            '9' => "፺",
            else => unreachable,
        },
        else => null,
    };
}

/// See `Layout.staysPlain`.
pub fn staysPlain(mark: u8, next: u8) bool {
    return switch (mark & ~caps_lock) {
        '.' => std.ascii.isDigit(next) or std.ascii.isAlphabetic(next & ~caps_lock),
        ',', ':', '-' => std.ascii.isDigit(next),
        else => false,
    };
}

test "no key is listed twice" {
    for (letters, 0..) |letter, i| {
        try std.testing.expect(vowel(letter.key) == null);
        for (letters[i + 1 ..]) |other| try std.testing.expect(letter.key != other.key);
    }
}
