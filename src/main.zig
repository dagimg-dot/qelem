//! Qelem: an Amharic keyboard. Picks what to run.
const std = @import("std");
const engine = @import("engine");

const usage =
    \\qelem type      turns the keys on standard input into Amharic
    \\
;

const Command = enum { type };

pub fn main(init: std.process.Init) !void {
    var args = init.minimal.args.iterate();
    _ = args.next();
    switch (std.meta.stringToEnum(Command, args.next() orelse fail(usage)) orelse fail(usage)) {
        .type => try typeLines(init.io),
    }
}

fn typeLines(io: std.Io) !void {
    var in_buf: [64 * 1024]u8 = undefined;
    var out_buf: [4096]u8 = undefined;
    var in = std.Io.File.stdin().readerStreaming(io, &in_buf);
    var out = std.Io.File.stdout().writerStreaming(io, &out_buf);

    while (try in.interface.takeDelimiter('\n')) |line| {
        try engine.typeAll(line, &out.interface);
        try out.interface.writeByte('\n');
        try out.interface.flush();
    }
}

fn fail(message: []const u8) noreturn {
    std.debug.print("{s}", .{message});
    std.process.exit(1);
}
