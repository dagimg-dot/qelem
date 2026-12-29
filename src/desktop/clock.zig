const std = @import("std");

/// Milliseconds since some moment in the past. Setting the clock doesn't
/// change it.
pub fn nowMs() i64 {
    var time: std.c.timespec = undefined;
    _ = std.c.clock_gettime(.MONOTONIC, &time);
    return @as(i64, time.sec) * 1000 + @divTrunc(time.nsec, std.time.ns_per_ms);
}
