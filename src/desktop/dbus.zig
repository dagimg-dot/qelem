//! As much D-Bus as a keyboard and its tray icon need: one connection that
//! answers calls and sends signals. Messages are described in the D-Bus specification under
//! "Message Protocol". Both ends run on this machine, so numbers are native.
const std = @import("std");

pub const Error = error{
    /// The address isn't one of a local socket.
    BadAddress,
    ConnectFailed,
    Refused,
    Disconnected,
};

pub const Kind = enum(u8) { call = 1, reply = 2, failure = 3, signal = 4, _ };

/// A message that came in. The texts are gone with the next `receive`.
pub const Message = struct {
    kind: Kind = @fromBackingInt(@intCast(0)),
    serial: u32 = 0,
    path: []const u8 = "",
    interface: []const u8 = "",
    member: []const u8 = "",
    sender: []const u8 = "",
    signature: []const u8 = "",
    body: Reader,
};

/// Reads values in order. Past the end everything is empty.
pub const Reader = struct {
    bytes: []const u8,
    at: usize = 0,

    pub fn uint(reader: *Reader) u32 {
        const slice = reader.take(4, 4) orelse return 0;
        return std.mem.readInt(u32, slice[0..4], .native);
    }

    pub fn string(reader: *Reader) []const u8 {
        const len = reader.uint();
        const slice = reader.take(1, @as(usize, len) + 1) orelse return "";
        return slice[0..len];
    }

    pub fn signature(reader: *Reader) []const u8 {
        const len = (reader.take(1, 1) orelse return "")[0];
        const slice = reader.take(1, @as(usize, len) + 1) orelse return "";
        return slice[0..len];
    }

    /// Structures start at a multiple of 8.
    pub fn structure(reader: *Reader) void {
        _ = reader.take(8, 0);
    }

    fn take(reader: *Reader, alignment: usize, len: usize) ?[]const u8 {
        const start = std.mem.alignForward(usize, reader.at, alignment);
        if (start > reader.bytes.len or len > reader.bytes.len - start) {
            reader.at = reader.bytes.len;
            return null;
        }
        reader.at = start + len;
        return reader.bytes[start..][0..len];
    }
};

/// Writes one message. The longest that Qelem sends has the tray's pictures,
/// about 10 KB.
pub const Writer = struct {
    bytes: [16 * 1024]u8 = undefined,
    len: usize = 0,

    pub fn uint(writer: *Writer, value: u32) void {
        writer.pad(4);
        writer.raw(std.mem.asBytes(&value));
    }

    pub fn boolean(writer: *Writer, value: bool) void {
        writer.uint(@intFromBool(value));
    }

    /// Object paths look the same.
    pub fn string(writer: *Writer, text: []const u8) void {
        writer.uint(@intCast(text.len));
        writer.raw(text);
        writer.raw(&.{0});
    }

    /// Also what a variant starts with.
    pub fn signature(writer: *Writer, text: []const u8) void {
        writer.raw(&.{@intCast(text.len)});
        writer.raw(text);
        writer.raw(&.{0});
    }

    pub fn structure(writer: *Writer) void {
        writer.pad(8);
    }

    /// Begins an array whose elements start at a multiple of `alignment`.
    pub fn array(writer: *Writer, alignment: usize) Array {
        writer.uint(0);
        const length_at = writer.len - 4;
        writer.pad(alignment);
        return .{ .length_at = length_at, .start = writer.len };
    }

    pub const Array = struct { length_at: usize, start: usize };

    pub fn end(writer: *Writer, list: Array) void {
        std.mem.writeInt(u32, writer.bytes[list.length_at..][0..4], @intCast(writer.len - list.start), .native);
    }

    fn pad(writer: *Writer, alignment: usize) void {
        const zeros: [8]u8 = @splat(0);
        writer.raw(zeros[0 .. std.mem.alignForward(usize, writer.len, alignment) - writer.len]);
    }

    /// Bytes as they are.
    pub fn raw(writer: *Writer, bytes: []const u8) void {
        @memcpy(writer.bytes[writer.len..][0..bytes.len], bytes);
        writer.len += bytes.len;
    }
};

pub const Connection = struct {
    fd: std.c.fd_t,
    serial: u32 = 0,
    buffer: [128 * 1024]u8 = undefined,

    /// `address` is like `unix:path=/run/user/1000/bus,guid=...`.
    pub fn open(connection: *Connection, address: []const u8) Error!void {
        connection.* = .{ .fd = try connect(address) };
        errdefer _ = std.c.close(connection.fd);

        var uid_buf: [16]u8 = undefined;
        const uid = std.fmt.bufPrint(&uid_buf, "{d}", .{std.c.getuid()}) catch unreachable;
        var hello_buf: [64]u8 = undefined;
        const greeting = std.fmt.bufPrint(&hello_buf, "\x00AUTH EXTERNAL {x}\r\n", .{uid}) catch unreachable;
        try connection.write(greeting);

        const answer = connection.buffer[0..3];
        try connection.read(answer);
        if (!std.mem.eql(u8, answer, "OK ")) return error.Refused;
        while (connection.buffer[0] != '\n') try connection.read(connection.buffer[0..1]);
        try connection.write("BEGIN\r\n");
    }

    pub fn close(connection: *Connection) void {
        _ = std.c.close(connection.fd);
    }

    /// Every bus wants to be greeted first.
    pub fn hello(connection: *Connection) Error!void {
        try connection.callBus("Hello", "", &.{});
    }

    /// Asks something of the bus itself. The answer comes in like any message.
    pub fn callBus(connection: *Connection, member: []const u8, signature: []const u8, body: *const Writer) Error!void {
        const bus = "org.freedesktop.DBus";
        try connection.send(.{
            .kind = .call,
            .path = "/org/freedesktop/DBus",
            .interface = bus,
            .member = member,
            .destination = bus,
            .signature = signature,
        }, body);
    }

    pub fn receive(connection: *Connection) Error!Message {
        while (true) {
            try connection.read(connection.buffer[0..16]);
            const body_len: usize = std.mem.readInt(u32, connection.buffer[4..8], .native);
            const fields_len: usize = std.mem.readInt(u32, connection.buffer[12..16], .native);
            const body_at = std.mem.alignForward(usize, 16 + fields_len, 8);
            const total = body_at + body_len;

            // Nothing that long is meant for a keyboard.
            if (total > connection.buffer.len) {
                try connection.skip(total - 16);
                continue;
            }

            try connection.read(connection.buffer[16..total]);
            return parse(connection.buffer[0..total], fields_len, body_at);
        }
    }

    /// Answers a call. `writer` has the values, of the types in `signature`.
    pub fn reply(connection: *Connection, call: Message, signature: []const u8, body: *const Writer) Error!void {
        try connection.send(.{ .kind = .reply, .reply_to = call.serial, .destination = call.sender, .signature = signature }, body);
    }

    pub fn unknown(connection: *Connection, call: Message) Error!void {
        try connection.send(.{ .kind = .failure, .reply_to = call.serial, .destination = call.sender, .failure = "org.freedesktop.DBus.Error.UnknownMethod" }, &.{});
    }

    const Head = struct {
        kind: Kind,
        path: []const u8 = "",
        interface: []const u8 = "",
        member: []const u8 = "",
        failure: []const u8 = "",
        reply_to: u32 = 0,
        destination: []const u8 = "",
        signature: []const u8 = "",
    };

    pub fn send(connection: *Connection, head: Head, body: *const Writer) Error!void {
        connection.serial += 1;
        var out: Writer = .{};
        const little = @import("builtin").cpu.arch.endian() == .little;
        out.raw(&.{ if (little) 'l' else 'B', @backingInt(head.kind), 0, 1 });
        out.uint(@intCast(body.len));
        out.uint(connection.serial);

        const fields = out.array(8);
        field(&out, 1, "o", head.path);
        field(&out, 2, "s", head.interface);
        field(&out, 3, "s", head.member);
        field(&out, 4, "s", head.failure);
        if (head.reply_to != 0) {
            out.structure();
            out.raw(&.{5});
            out.signature("u");
            out.uint(head.reply_to);
        }
        field(&out, 6, "s", head.destination);
        if (head.signature.len > 0) {
            out.structure();
            out.raw(&.{8});
            out.signature("g");
            out.signature(head.signature);
        }
        out.end(fields);

        out.structure();
        out.raw(body.bytes[0..body.len]);
        try connection.write(out.bytes[0..out.len]);
    }

    fn field(out: *Writer, code: u8, signature: []const u8, text: []const u8) void {
        if (text.len == 0) return;
        out.structure();
        out.raw(&.{code});
        out.signature(signature);
        out.string(text);
    }

    fn read(connection: *Connection, into: []u8) Error!void {
        var at: usize = 0;
        while (at < into.len) {
            const got = std.c.recv(connection.fd, into[at..].ptr, into.len - at, 0);
            if (got == 0) return error.Disconnected;
            if (got < 0) if (std.c._errno().* == @backingInt(std.c.E.INTR)) continue else return error.Disconnected;
            at += @intCast(got);
        }
    }

    fn skip(connection: *Connection, len: usize) Error!void {
        var left = len;
        while (left > 0) {
            const part = @min(left, connection.buffer.len);
            try connection.read(connection.buffer[0..part]);
            left -= part;
        }
    }

    fn write(connection: *Connection, bytes: []const u8) Error!void {
        var at: usize = 0;
        while (at < bytes.len) {
            const sent = std.c.send(connection.fd, bytes[at..].ptr, bytes.len - at, std.c.MSG.NOSIGNAL);
            if (sent < 0) if (std.c._errno().* == @backingInt(std.c.E.INTR)) continue else return error.Disconnected;
            at += @intCast(sent);
        }
    }
};

fn parse(bytes: []const u8, fields_len: usize, body_at: usize) Message {
    var message: Message = .{
        .kind = @fromBackingInt(@intCast(bytes[1])),
        .serial = std.mem.readInt(u32, bytes[8..12], .native),
        .body = .{ .bytes = bytes[body_at..] },
    };

    // Counts from the start of the message, because of the alignment.
    var fields: Reader = .{ .bytes = bytes[0 .. 16 + fields_len], .at = 16 };
    while (fields.at < fields.bytes.len) {
        fields.structure();
        const code = (fields.take(1, 1) orelse break)[0];
        const signature = fields.signature();
        if (signature.len != 1) break;
        const value = switch (signature[0]) {
            's', 'o' => fields.string(),
            'g' => fields.signature(),
            'u' => number: {
                _ = fields.uint();
                break :number "";
            },
            else => break,
        };
        switch (code) {
            1 => message.path = value,
            2 => message.interface = value,
            3 => message.member = value,
            7 => message.sender = value,
            8 => message.signature = value,
            else => {},
        }
    }
    return message;
}

fn connect(address: []const u8) Error!std.c.fd_t {
    if (!std.mem.startsWith(u8, address, "unix:")) return error.BadAddress;
    var parts = std.mem.tokenizeAny(u8, address["unix:".len..], ",");
    while (parts.next()) |part| {
        // Names in the abstract namespace start with a zero.
        const abstract = std.mem.startsWith(u8, part, "abstract=");
        if (!abstract and !std.mem.startsWith(u8, part, "path=")) continue;
        const name = part[std.mem.findScalar(u8, part, '=').? + 1 ..];

        var socket: std.c.sockaddr.un = .{ .path = @splat(0) };
        const start: usize = @intFromBool(abstract);
        if (name.len + start >= socket.path.len) return error.BadAddress;
        for (socket.path[start..][0..name.len], name) |*to, from| to.* = from;
        const len = @offsetOf(std.c.sockaddr.un, "path") + start + name.len + @intFromBool(!abstract);

        const fd = std.c.socket(std.c.AF.UNIX, std.c.SOCK.STREAM | std.c.SOCK.CLOEXEC, 0);
        if (fd < 0) return error.ConnectFailed;
        if (std.c.connect(fd, @ptrCast(&socket), @intCast(len)) == 0) return fd;
        _ = std.c.close(fd);
        return error.ConnectFailed;
    }
    return error.BadAddress;
}

test "what is written can be read" {
    var writer: Writer = .{};
    writer.string("ሰላም");
    writer.boolean(true);
    writer.structure();
    const list = writer.array(8);
    writer.uint(7);
    writer.end(list);
    writer.signature("(uu)");

    var reader: Reader = .{ .bytes = writer.bytes[0..writer.len] };
    try std.testing.expectEqualStrings("ሰላም", reader.string());
    try std.testing.expectEqual(1, reader.uint());
    reader.structure();
    try std.testing.expectEqual(4, reader.uint());
    reader.structure();
    try std.testing.expectEqual(7, reader.uint());
    try std.testing.expectEqualStrings("(uu)", reader.signature());
    try std.testing.expectEqual(0, reader.uint());
    try std.testing.expectEqualStrings("", reader.string());
}

test "no broken message can crash it" {
    var random: std.Random.DefaultPrng = .init(1);
    var bytes: [96]u8 = undefined;
    for (0..50_000) |_| {
        random.fill(&bytes);
        const fields_len = random.random().uintLessThan(usize, 64);
        var message = parse(&bytes, fields_len, std.mem.alignForward(usize, 16 + fields_len, 8));
        _ = message.body.string();
        message.body.structure();
        _ = message.body.uint();
    }
}
