//! Qelem's mark: the four dots that end an Amharic sentence. In English only
//! one of them is lit, the English full stop. Drawn by its formula, so there
//! is no picture or font to load. assets/ has the same shape.
const std = @import("std");

/// The mark is drawn on a square this wide.
const side = 64.0;
/// Middles of the dots. The first is the one that stays lit.
const middles = [_][2]f32{ .{ 17, 47 }, .{ 17, 17 }, .{ 47, 17 }, .{ 47, 47 } };
const half = 9.2;
const corner = 3.6;
/// How much is left of a dot that isn't lit.
const dim = 0.28;

/// How much of the pixel at `x`, `y` the mark covers, from 0 to 1, when it is
/// `size` pixels wide. `lit` goes from 0 for English to 1 for Amharic.
pub fn cover(x: usize, y: usize, size: f32, lit: f32) f32 {
    const pixel = side / size;
    const px = (@as(f32, @floatFromInt(x)) + 0.5) * pixel;
    const py = (@as(f32, @floatFromInt(y)) + 0.5) * pixel;

    var sum: f32 = 0;
    for (middles, 0..) |middle, n| {
        const dx = px - middle[0];
        const dy = py - middle[1];
        // The dots stand on a corner: turned by an eighth.
        const away = distance((dx + dy) * std.math.sqrt1_2, (dx - dy) * std.math.sqrt1_2, half, corner);
        const strength = if (n == 0) 1 else dim + (1 - dim) * lit;
        sum += std.math.clamp(0.5 - away / pixel, 0, 1) * strength;
    }
    return @min(sum, 1);
}

/// How far a point is from the edge of a square with round corners around 0, 0.
/// Below zero inside.
pub fn distance(x: f32, y: f32, half_side: f32, radius: f32) f32 {
    const qx = @abs(x) - (half_side - radius);
    const qy = @abs(y) - (half_side - radius);
    const outside = std.math.hypot(@max(qx, 0), @max(qy, 0));
    return outside + @min(@max(qx, qy), 0) - radius;
}

test "English has one dot lit, Amharic four" {
    for (middles, 0..) |middle, n| {
        const x: usize = @intFromFloat(middle[0]);
        const y: usize = @intFromFloat(middle[1]);
        try std.testing.expectApproxEqAbs(1, cover(x, y, 64, 1), 0.001);
        try std.testing.expectApproxEqAbs(@as(f32, if (n == 0) 1 else dim), cover(x, y, 64, 0), 0.001);
    }
    try std.testing.expectEqual(0, cover(32, 32, 64, 1));
    try std.testing.expectEqual(0, cover(0, 0, 64, 1));
}
