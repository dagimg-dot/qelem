//! The ways of typing. Each has its own table in `layouts/`.
const Text = @import("text.zig").Text;
const default = @import("layouts/default.zig");

pub const Layout = enum(u8) {
    default,

    /// What `keys` type together, or null if they don't form one thing.
    pub fn lookup(layout: Layout, keys: []const u8) ?Text {
        return switch (layout) {
            .default => default.lookup(keys),
        };
    }

    /// Whether `mark` is typed as it is because of the key after it, as the dot
    /// in 3.5.
    pub fn staysPlain(layout: Layout, mark: u8, next: u8) bool {
        return switch (layout) {
            .default => default.staysPlain(mark, next),
        };
    }
};

test {
    _ = default;
}
