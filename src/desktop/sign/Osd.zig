//! The sign on the screen when the language changes: the mark on a dark tile,
//! near the bottom, for about a second. It takes no clicks and no keys. Needs
//! wlr-layer-shell, which everything but GNOME has. GNOME has its own sign.
const std = @import("std");
const nowMs = @import("../clock.zig").nowMs;
const wl = @import("../wl.zig");
const mark = @import("mark.zig");

const Osd = @This();

const tile = 72;
const mark_side = 40;
const corner = 8;
const above_edge = 44;

const appear_ms = 90;
const light_ms = 160;
const stay_ms = 900;
const vanish_ms = 160;

/// The compositor counts scales in parts of 120.
const one = 120;
const max_scale = 3;
const max_pixels = tile * max_scale;
const frame_bytes = max_pixels * max_pixels * 4;

display: *wl.Display,
compositor: ?*wl.Proxy = null,
shm: ?*wl.Proxy = null,
layer_shell: ?*wl.Proxy = null,
viewporter: ?*wl.Proxy = null,
fractional_scales: ?*wl.Proxy = null,
window: ?Window = null,

const Window = struct {
    surface: *wl.Proxy,
    layer: *wl.Proxy,
    viewport: ?*wl.Proxy,
    scale_watch: ?*wl.Proxy,
    scale: u32,
    frame: ?*wl.Proxy = null,
    configured: bool = false,
    closed: bool = false,

    memory: []align(std.heap.page_size_min) u8,
    pool: *wl.Proxy,
    /// One is drawn while the other is on the screen.
    halves: [2]Half = .{ .{}, .{} },

    on: bool,
    /// How lit the other dots were when the language changed.
    lit_from: f32,
    changed_at: i64,
    appeared_at: i64,
};

const Half = struct { buffer: ?*wl.Proxy = null, busy: bool = false };

/// False when this desktop has no way to do it.
pub fn open(osd: *Osd) bool {
    osd.* = .{ .display = wl.wl_display_connect(null) orelse return false };
    wl.listen(wl.registry.get(osd.display), &registry_listener, osd);
    const answered = wl.wl_display_roundtrip(osd.display) >= 0;
    if (answered and osd.compositor != null and osd.shm != null and osd.layer_shell != null) return true;
    osd.close();
    return false;
}

pub fn close(osd: *Osd) void {
    if (osd.window != null) osd.closeWindow();
    wl.wl_display_disconnect(osd.display);
}

pub fn fd(osd: *const Osd) c_int {
    return wl.wl_display_get_fd(osd.display);
}

/// Before sleeping. False when the compositor is gone.
pub fn prepare(osd: *Osd) bool {
    while (wl.wl_display_prepare_read(osd.display) != 0) {
        if (wl.wl_display_dispatch_pending(osd.display) < 0) return false;
    }
    _ = wl.wl_display_flush(osd.display);
    return true;
}

/// After sleeping. False when the compositor is gone.
pub fn finish(osd: *Osd, readable: bool) bool {
    if (readable) {
        if (wl.wl_display_read_events(osd.display) < 0) return false;
    } else {
        wl.wl_display_cancel_read(osd.display);
    }
    if (wl.wl_display_dispatch_pending(osd.display) < 0) return false;
    osd.tick(nowMs());
    return true;
}

/// How long to sleep at most.
pub fn timeout(osd: *const Osd) c_int {
    const window = &(osd.window orelse return -1);
    const now = nowMs();
    // Both pictures were in use, so try again soon.
    if (window.configured and window.frame == null and isMoving(window, now)) return 16;
    const age = now - window.changed_at;
    const next: i64 = if (age < stay_ms) stay_ms else stay_ms + vanish_ms;
    return @intCast(std.math.clamp(next - age, 0, 1000));
}

pub fn show(osd: *Osd, on: bool) void {
    const now = nowMs();
    if (osd.window) |*window| {
        window.lit_from = lit(window, now);
        // One that was leaving comes back at once.
        if (now - window.changed_at > stay_ms) window.appeared_at = now - appear_ms;
        window.changed_at = now;
        window.on = on;
        return osd.draw(now);
    }
    osd.openWindow(on, now) catch {};
}

fn tick(osd: *Osd, now: i64) void {
    const window = &(osd.window orelse return);
    const age = now - window.changed_at;
    if (window.closed or age >= stay_ms + vanish_ms) return osd.closeWindow();
    if (window.frame == null and isMoving(window, now)) osd.draw(now);
}

fn openWindow(osd: *Osd, on: bool, now: i64) error{NoMemory}!void {
    const memory_fd = std.c.memfd_create("qelem", 1); // closes when a program is started
    if (memory_fd < 0) return error.NoMemory;
    defer _ = std.c.close(memory_fd);
    if (std.c.ftruncate(memory_fd, 2 * frame_bytes) != 0) return error.NoMemory;
    const memory = std.c.mmap(null, 2 * frame_bytes, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, memory_fd, 0);
    if (memory == std.c.MAP_FAILED) return error.NoMemory;

    const surface = wl.compositor.createSurface(osd.compositor.?);
    // Without an output the compositor takes the one in use.
    const layer = wl.layer_shell.getLayerSurface(osd.layer_shell.?, surface, "qelem");
    osd.window = .{
        .surface = surface,
        .layer = layer,
        .viewport = if (osd.viewporter) |viewporter| wl.viewport.get(viewporter, surface) else null,
        .scale_watch = null,
        // Too sharp is fine until the compositor tells the real one.
        .scale = if (osd.viewporter != null) 2 * one else one,
        .memory = @as([*]align(std.heap.page_size_min) u8, @ptrCast(@alignCast(memory)))[0 .. 2 * frame_bytes],
        .pool = wl.shm.createPool(osd.shm.?, memory_fd, 2 * frame_bytes),
        .on = on,
        .lit_from = if (on) 0 else 1,
        .changed_at = now,
        .appeared_at = now,
    };
    const window = &osd.window.?;

    wl.listen(layer, &layer_listener, osd);
    if (osd.fractional_scales) |scales| if (window.viewport != null) {
        window.scale_watch = wl.fractional_scale.get(scales, surface);
        wl.listen(window.scale_watch.?, &scale_listener, osd);
    };

    const nowhere = wl.compositor.createRegion(osd.compositor.?);
    wl.surface.setInputRegion(surface, nowhere);
    wl.region.free(nowhere);

    wl.layer_surface.setSize(layer, tile, tile);
    wl.layer_surface.setAnchor(layer, wl.layer_surface.bottom);
    wl.layer_surface.setMargin(layer, 0, 0, above_edge, 0);
    if (window.viewport) |viewport| wl.viewport.setDestination(viewport, tile, tile);
    wl.surface.commit(surface);
}

fn closeWindow(osd: *Osd) void {
    const window = &osd.window.?;
    if (window.frame) |frame| wl.callback.free(frame);
    if (window.scale_watch) |watch| wl.fractional_scale.free(watch);
    if (window.viewport) |viewport| wl.viewport.free(viewport);
    wl.layer_surface.free(window.layer);
    wl.surface.free(window.surface);
    for (window.halves) |half| if (half.buffer) |buffer| wl.buffer.free(buffer);
    wl.shm.freePool(window.pool);
    _ = std.c.munmap(window.memory.ptr, window.memory.len);
    osd.window = null;
}

fn draw(osd: *Osd, now: i64) void {
    const window = &(osd.window orelse return);
    if (!window.configured) return;
    const n: usize = if (!window.halves[0].busy) 0 else if (!window.halves[1].busy) 1 else return;
    const half = &window.halves[n];

    const pixels = tile * window.scale / one;
    const bytes = window.memory[n * frame_bytes ..][0 .. pixels * pixels * 4];
    paint(@ptrCast(@alignCast(bytes)), pixels, opacity(window, now), lit(window, now));

    if (half.buffer) |buffer| wl.buffer.free(buffer);
    half.buffer = wl.shm.createBuffer(window.pool, @intCast(n * frame_bytes), @intCast(pixels));
    half.busy = true;
    wl.listen(half.buffer.?, &buffer_listener, half);

    wl.surface.attach(window.surface, half.buffer.?);
    wl.surface.damage(window.surface, tile, tile);
    if (window.frame == null and isMoving(window, now)) {
        window.frame = wl.surface.frame(window.surface);
        wl.listen(window.frame.?, &frame_listener, osd);
    }
    wl.surface.commit(window.surface);
}

fn paint(to: []u32, size: u32, alpha: f32, lit_now: f32) void {
    const scale = @as(f32, @floatFromInt(size)) / tile;
    const middle = @as(f32, @floatFromInt(size)) / 2;
    const mark_size: u32 = @intFromFloat(@round(mark_side * scale));
    const inset = (size - mark_size) / 2;

    for (0..size) |y| for (0..size) |x| {
        const px = @as(f32, @floatFromInt(x)) + 0.5 - middle;
        const py = @as(f32, @floatFromInt(y)) + 0.5 - middle;
        const inside = std.math.clamp(0.5 - mark.distance(px, py, middle, corner * scale), 0, 1);

        const in_mark = x >= inset and y >= inset and x < inset + mark_size and y < inset + mark_size;
        const white = if (in_mark) mark.cover(x - inset, y - inset, @floatFromInt(mark_size), lit_now) else 0;
        to[y * size + x] = blend(white, inside * alpha);
    };
}

/// White over the tile's near black, times how much shows.
fn blend(white: f32, shows: f32) u32 {
    const ground = [3]f32{ 0x12, 0x13, 0x16 };
    const solid = 0.94 + 0.06 * white;
    var pixel: u32 = @as(u32, @intFromFloat(@round(255 * solid * shows))) << 24;
    for (ground, 0..) |dark, n| {
        const value = (dark * 0.94 * (1 - white) + 255 * white) * shows;
        pixel |= @as(u32, @intFromFloat(@round(value))) << @intCast(16 - 8 * n);
    }
    return pixel;
}

fn opacity(window: *const Window, now: i64) f32 {
    const leaving = now - window.changed_at - stay_ms;
    if (leaving > 0) return 1 - part(leaving, vanish_ms);
    return part(now - window.appeared_at, appear_ms);
}

fn lit(window: *const Window, now: i64) f32 {
    const target: f32 = if (window.on) 1 else 0;
    const left = 1 - part(now - window.changed_at, light_ms);
    // Quick at first, then it settles.
    return target + (window.lit_from - target) * left * left;
}

fn isMoving(window: *const Window, now: i64) bool {
    const age = now - window.changed_at;
    return age < light_ms or now - window.appeared_at < appear_ms or age >= stay_ms;
}

fn part(ms: i64, of: i64) f32 {
    return std.math.clamp(@as(f32, @floatFromInt(ms)) / @as(f32, @floatFromInt(of)), 0, 1);
}

// What the compositor says.

const registry_listener: wl.registry.Listener = .{ .global = onGlobal, .global_remove = onGlobalRemove };
const layer_listener: wl.layer_surface.Listener = .{ .configure = onConfigure, .closed = onClosed };
const scale_listener: wl.fractional_scale.Listener = .{ .preferred_scale = onScale };
const frame_listener: wl.callback.Listener = .{ .done = onFrame };
const buffer_listener: wl.buffer.Listener = .{ .release = onRelease };

fn self(data: ?*anyopaque) *Osd {
    return @ptrCast(@alignCast(data));
}

fn onGlobal(data: ?*anyopaque, registry: *wl.Proxy, name: u32, interface: [*:0]const u8, _: u32) callconv(.c) void {
    const osd = self(data);
    const wanted = .{
        .{ &osd.compositor, &wl.wl_compositor_interface },
        .{ &osd.shm, &wl.wl_shm_interface },
        .{ &osd.layer_shell, &wl.zwlr_layer_shell_v1_interface },
        .{ &osd.viewporter, &wl.wp_viewporter_interface },
        .{ &osd.fractional_scales, &wl.wp_fractional_scale_manager_v1_interface },
    };
    wl.registry.bindWanted(registry, name, interface, wanted);
}

fn onGlobalRemove(_: ?*anyopaque, _: *wl.Proxy, _: u32) callconv(.c) void {}

fn onConfigure(data: ?*anyopaque, layer: *wl.Proxy, serial: u32, _: u32, _: u32) callconv(.c) void {
    const osd = self(data);
    wl.layer_surface.ackConfigure(layer, serial);
    osd.window.?.configured = true;
    osd.draw(nowMs());
}

/// Its screen went away.
fn onClosed(data: ?*anyopaque, _: *wl.Proxy) callconv(.c) void {
    self(data).window.?.closed = true;
}

fn onScale(data: ?*anyopaque, _: *wl.Proxy, scale: u32) callconv(.c) void {
    const osd = self(data);
    osd.window.?.scale = std.math.clamp(scale, one, max_scale * one);
    osd.draw(nowMs());
}

fn onFrame(data: ?*anyopaque, frame: *wl.Proxy, _: u32) callconv(.c) void {
    const osd = self(data);
    wl.callback.free(frame);
    osd.window.?.frame = null;
    osd.draw(nowMs());
}

fn onRelease(data: ?*anyopaque, _: *wl.Proxy) callconv(.c) void {
    const half: *Half = @ptrCast(@alignCast(data));
    half.busy = false;
}

test "the tile is dark with a clear corner, and gone when it has faded" {
    var pixels: [tile * tile]u32 = undefined;
    paint(&pixels, tile, 1, 1);
    try std.testing.expectEqual(0, pixels[0]);
    try std.testing.expectEqual(0xf0, pixels[(tile / 2) * tile + tile / 2] >> 24);
    paint(&pixels, tile, 0, 1);
    try std.testing.expect(std.mem.allEqual(u32, &pixels, 0));
}
