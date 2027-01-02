const std = @import("std");
const Engine = @import("root.zig").Engine;
const Layout = @import("root.zig").Layout;
const typeAll = @import("root.zig").typeAll;

fn expectTyped(expected: []const u8, keys: []const u8) !void {
    try expectTypedIn(.default, expected, keys);
}

fn expectTypedIn(layout: Layout, expected: []const u8, keys: []const u8) !void {
    var buf: [512]u8 = undefined;
    var writer: std.Io.Writer = .fixed(&buf);
    try typeAll(layout, keys, &writer);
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

test "what isn't English stays as it is" {
    for (std.enums.values(Layout)) |layout| try expectTypedIn(layout, "é ሰ", "é ሰ");
}

fn expectPowerGeez(expected: []const u8, keys: []const u8) !void {
    try expectTypedIn(.power_geez, expected, keys);
}

test "Power Ge'ez: words" {
    try expectPowerGeez("ሰላም", "slame");
    try expectPowerGeez("መላክ", "mlake");
    try expectPowerGeez("መልአክ", "mlexke");
    try expectPowerGeez("አማርኛ", "xmareNa");
    try expectPowerGeez("ኢትዮጵያ", "xiteYoPeYa");
    try expectPowerGeez("ፀሐይ", "|T|HYe");
    try expectPowerGeez("መጽሐፍ", "m|te|Hfe");
    try expectPowerGeez("ሽሮ", "|se|ro");
    try expectPowerGeez("ቋንቋ", "|qwa|ne|qwa|");
    try expectPowerGeez("ሰላም ነው።", "slame nwe::");
}

test "Power Ge'ez: every letter" {
    try expectPowerGeez("ሀለሐመሠረሰቀቐበቨተቸ", "hlHmSrsqQbvtc");
    try expectPowerGeez("ነኘአከወዐዘዠየደጀገ", "nNxkwXzZYdjg");
    try expectPowerGeez("ጠጨጰፈፐ", "TCPfp");
    try expectPowerGeez("ኀኸሸጸፀ", "|hHstT");
    try expectPowerGeez("ሰሱሲሳሴስሶ", "ssusisasyseso");
    try expectPowerGeez("ሸሹሺሻሼሽሾ", "|ssusisasyseso");
    try expectPowerGeez("አኡኢኣኤእኦ", "xxuxixaxyxexo");
    try expectPowerGeez("ዐዑዒዓዔዕዖ", "XXuXiXaXyXeXo");
    try expectPowerGeez("ኧ", "@");
}

test "Power Ge'ez: wa letters take Caps Lock" {
    try expectPowerGeez("ሏሟሯሷቧቷቿኗኟዟዧዷጇጧጯፏቯ", "|lwamwarwaswabwatwacwanwaNwazwaZwadwajwaTwaCwafwavwa");
    try expectPowerGeez("ሿጿ", "|shwatswa");
    try expectPowerGeez("ኰኲኵኳኴ", "|kwokwikwukwakwe");
    try expectPowerGeez("ጐጒጕጓጔ", "|gwogwigwugwagwe");
    try expectPowerGeez("ቈቊቍቋቌ", "|qwoqwiqwuqwaqwe");
    try expectPowerGeez("ኈኊኍኋኌ", "|hwohwihwuhwahwe");
    try expectPowerGeez("ከዋ", "kwa");
    try expectPowerGeez("ኸዋ", "|Hwa");
}

test "Power Ge'ez: two letters that only begin like a wa letter" {
    try expectPowerGeez("ከወ", "|kw");
    try expectPowerGeez("ከዌ", "|kwy");
    try expectPowerGeez("ለዉ", "|lwu");
    try expectPowerGeez("ሸኀ", "|sh");
    try expectPowerGeez("ሸኃ", "|sha");
    try expectPowerGeez("ጸሸ", "|ts");
    try expectPowerGeez("ጸሻ", "|tsa");
    try expectPowerGeez("ጸሿ", "|tshwa");
    try expectPowerGeez("ሸኀሸ", "|shs");
    // Without Caps Lock there is nothing to wait for.
    try expectPowerGeez("ሰሀ", "sh");
    try expectPowerGeez("ሸሀ", "|s|h");
}

test "Power Ge'ez: Shift and vowels that mean nothing" {
    try expectPowerGeez("ለከፈቨደገ", "LKFVDG");
    try expectPowerGeez("ላ", "lA");
    try expectPowerGeez("", "aeiouy");
    try expectPowerGeez("ላለ", "laal");
}

test "Power Ge'ez: signs and numbers" {
    try expectPowerGeez("፡ ። ፣ ፤ ፦ ፥ « »", ": :: , ; - . < >");
    try expectPowerGeez("፡ ። ፣ ፤ ፦ ፥ « »", "|: :: , ; - . < >");
    try expectPowerGeez("፻፳፴፵፶፷፸፹፺፼", "|1234567890");
    try expectPowerGeez("፳፻፲፰", "`2018");
    try expectPowerGeez("2018 3.5 1,000 3:30 2026-01-02", "2018 3.5 1,000 3:30 2026-01-02");
    try expectPowerGeez("ዓ.ም", "Xa.me");
    try expectPowerGeez("ምን? (ሰ)!", "mene? (s)!");
}

test "Power Ge'ez: backspace takes back one key" {
    var engine: Engine = .{ .layout = .power_geez };
    for ("shwa") |key| _ = engine.press(key, true);

    for ([_][]const u8{ "ሿ", "ሸኀወ", "ሸኀ", "ሸ" }) |shown| {
        const pending = engine.pending();
        try std.testing.expectEqualStrings(shown, pending.slice());
        try std.testing.expect(engine.backspace());
    }
    try std.testing.expect(!engine.backspace());

    // A vowel that typed nothing isn't there to take back.
    _ = engine.press('a', false);
    try std.testing.expect(!engine.backspace());
}

test "other keys pass through after the letter" {
    var engine: Engine = .{};
    _ = engine.press('l', false);

    const result = engine.press(' ', false);
    try std.testing.expectEqualStrings("ል", result.commit.slice());
    try std.testing.expect(result.forward);
    try std.testing.expectEqual(0, engine.len);
}

test "backspace takes back one key" {
    var engine: Engine = .{};
    for ("lee") |key| _ = engine.press(key, false);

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
    for ("lWa") |key| _ = engine.press(key, false);
    try std.testing.expect(engine.backspace());
    const pending = engine.pending();
    try std.testing.expectEqualStrings("ል", pending.slice());

    // The separator is invisible, so the app's own letter goes.
    engine.reset();
    for ("l'") |key| _ = engine.press(key, false);
    try std.testing.expect(!engine.backspace());
    try std.testing.expectEqual(0, engine.len);
}

test "random keys" {
    for (std.enums.values(Layout)) |layout| try pressRandomly(layout);
}

fn pressRandomly(layout: Layout) !void {
    var prng: std.Random.DefaultPrng = .init(std.testing.random_seed);
    const random = prng.random();
    const likely = "aeiouAEIOUWY'`.,:;?*-hslkgqSHK0123";

    var engine: Engine = .{ .layout = layout };
    for (0..200_000) |_| {
        const before = engine.pending();
        const key = if (random.boolean()) likely[random.uintLessThan(usize, likely.len)] else random.intRangeAtMost(u8, ' ', '~');
        const result = engine.press(key, random.boolean());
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
