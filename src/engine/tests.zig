const std = @import("std");
const letters = @import("letters.zig");
const Engine = @import("root.zig").Engine;
const typeAll = @import("root.zig").typeAll;

fn expectTyped(expected: []const u8, keys: []const u8) !void {
    var buf: [512]u8 = undefined;
    var writer: std.Io.Writer = .fixed(&buf);
    try typeAll(keys, &writer);
    std.testing.expectEqualStrings(expected, writer.buffered()) catch |err| {
        std.debug.print("typed: {s}\n", .{keys});
        return err;
    };
}

test "words" {
    try expectTyped("ሰላም", "selam");
    try expectTyped("አማርኛ", "amarNa");
    try expectTyped("ኢትዮጵያ", "ityoPya");
    try expectTyped("ናችሁ", "nachu");
    try expectTyped("ሥራ", "ssra");
    try expectTyped("ስራ", "sra");
    try expectTyped("መጽሐፍ", "meSHef");
    try expectTyped("ፀሐይ", "SSeHey");
    try expectTyped("ቋንቋ", "quanqua");
    try expectTyped("ቋንቋ", "qWanqWa");
    try expectTyped("ሽሮ", "xro");
    try expectTyped("ሰላም ነው።", "selam new.");
}

test "the fifth form has three spellings" {
    try expectTyped("ቤት ቤት ቤት", "bEt beet biet");
}

test "ua is a wa letter, except before another a" {
    try expectTyped("በኋላ", "behuala");
    try expectTyped("በኋላ", "behWala");
    try expectTyped("ሉዓላዊነት", "luaalawinet");
    try expectTyped("ሉአላዊነት", "lu'alawinet");
}

test "a quote separates letters" {
    try expectTyped("መላክ", "melak");
    try expectTyped("መልአክ", "mel'ak");
    try expectTyped("በእንዲህ", "be'endih");
    try expectTyped("በእንዲህ", "beIndih");
    try expectTyped("ስስ", "s's");
    try expectTyped("ል'", "l''");
}

test "dots, commas and colons" {
    try expectTyped("3.5", "3.5");
    try expectTyped("1,000", "1,000");
    try expectTyped("3:30", "3:30");
    try expectTyped("ዓ.ም.", "aa.m.'");
    try expectTyped("ነው። እና", "new. ena");
    try expectTyped("ነው።", "new::");
    try expectTyped("አንድ፣ ሁለት፤", "and, hulet;");
    try expectTyped("ምን?", "mn?");
    try expectTyped("እ...", "e...");
    try expectTyped("፳፻፲፰ ዓ.ም", "`2018 aa.m");
}

test "other keys pass through after the letter" {
    var engine: Engine = .{};
    _ = engine.press('l');

    const result = engine.press(' ');
    try std.testing.expectEqualStrings("ል", result.commit.slice());
    try std.testing.expect(result.forward);
    try std.testing.expectEqual(0, engine.len);
}

test "backspace takes back one key" {
    var engine: Engine = .{};
    for ("lee") |key| _ = engine.press(key);

    for ([_][]const u8{ "ሌ", "ለ", "ል" }) |shown| {
        const pending = engine.pending();
        try std.testing.expectEqualStrings(shown, pending.slice());
        try std.testing.expect(engine.backspace());
    }
    try std.testing.expectEqual(0, engine.len);
    try std.testing.expect(!engine.backspace());
}

test "backspace skips keys that changed nothing" {
    var engine: Engine = .{};
    for ("lWa") |key| _ = engine.press(key);
    try std.testing.expect(engine.backspace());
    const pending = engine.pending();
    try std.testing.expectEqualStrings("ል", pending.slice());

    // The separator is invisible, so the app's own letter goes.
    engine.reset();
    for ("l'") |key| _ = engine.press(key);
    try std.testing.expect(!engine.backspace());
    try std.testing.expectEqual(0, engine.len);
}

test "random keys" {
    var prng: std.Random.DefaultPrng = .init(std.testing.random_seed);
    const random = prng.random();
    const likely = "aeiouAEIOUWY'`.,:;?*-hslkgqSHK0123";

    var engine: Engine = .{};
    for (0..200_000) |_| {
        const before = engine.pending();
        const key = if (random.boolean()) likely[random.uintLessThan(usize, likely.len)] else random.intRangeAtMost(u8, ' ', '~');
        const result = engine.press(key);
        const after = engine.pending();

        try std.testing.expect(std.unicode.utf8ValidateSlice(result.commit.slice()));
        try std.testing.expect(std.unicode.utf8ValidateSlice(after.slice()));

        // A forwarded key leaves nothing behind that could come out after it.
        if (result.forward) try std.testing.expectEqual(0, engine.len);

        // A letter that is no longer pending was handed over, never dropped.
        if (engine.len == 1 and before.len > 0 and !result.forward) try std.testing.expect(result.commit.len > 0);

        if (random.uintLessThan(u8, 20) == 0) {
            while (engine.backspace()) {}
            try std.testing.expectEqual(0, engine.len);
        }
    }
}

/// Where Qelem differs from am-sera on purpose. Anything else is a mistake.
fn differs(keys: []const u8) bool {
    // Digits after a letter, as in `s2`.
    if (keys[0] != '`') for (keys) |key| if (std.ascii.isDigit(key)) return true;
    // ዸ, ጘ and ቐ.
    if (std.mem.findScalar(u8, "DGQ", keys[0]) != null) return true;

    for ([_][]const u8{ ":", ":::", "...", "???", ":|:" }) |other| if (std.mem.eql(u8, keys, other)) return true;
    return false;
}

test "types what am-sera types" {
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    const rules = std.Io.Dir.cwd().readFileAlloc(io, "/usr/share/m17n/am-sera.mim", gpa, .limited(1 << 20)) catch return error.SkipZigTest;
    defer gpa.free(rules);

    var compared: usize = 0;
    var lines = std.mem.splitScalar(u8, rules, '\n');
    while (lines.next()) |line| {
        // A rule reads ("la" ?ላ), or ("`1000" "፲፻").
        const start = std.mem.find(u8, line, "(\"") orelse continue;
        const rest = line[start + 2 ..];
        const end = std.mem.findScalar(u8, rest, '"') orelse continue;
        const keys = rest[0..end];
        const value = std.mem.trimStart(u8, rest[end + 1 ..], " \t");
        if (keys.len == 0 or value.len < 2) continue;

        const expected = switch (value[0]) {
            '?' => value[1 .. std.mem.findScalarLast(u8, value, ')') orelse continue],
            '"' => value[1 .. 1 + (std.mem.findScalar(u8, value[1..], '"') orelse continue)],
            else => continue,
        };
        if (value[0] == '?' and std.mem.findScalar(u8, value, ';') != null) continue;
        if (differs(keys)) continue;

        try expectTyped(expected, keys);
        compared += 1;
    }

    try std.testing.expect(compared > 500);
}
