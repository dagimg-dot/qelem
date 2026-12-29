//! libwayland-client, declared by hand: every object is a `*Proxy`, and every
//! request goes out by its number in the protocol file. The interface tables
//! come from `wayland-scanner`, see build.zig.
const std = @import("std");

pub const Proxy = opaque {};
pub const Display = opaque {};

pub const Interface = extern struct {
    name: [*:0]const u8,
    version: c_int,
    method_count: c_int,
    methods: ?*const anyopaque,
    event_count: c_int,
    events: ?*const anyopaque,
};

/// One argument, named by its letter in the message's signature.
const Arg = extern union {
    i: i32,
    u: u32,
    s: ?[*:0]const u8,
    o: ?*Proxy,
    /// A new object. Always 0, libwayland fills it in.
    n: u32,
    h: i32,
};

pub extern fn wl_display_connect(name: ?[*:0]const u8) ?*Display;
pub extern fn wl_display_disconnect(d: *Display) void;
pub extern fn wl_display_get_fd(d: *Display) c_int;
pub extern fn wl_display_roundtrip(d: *Display) c_int;
pub extern fn wl_display_flush(d: *Display) c_int;
pub extern fn wl_display_prepare_read(d: *Display) c_int;
pub extern fn wl_display_cancel_read(d: *Display) void;
pub extern fn wl_display_read_events(d: *Display) c_int;
pub extern fn wl_display_dispatch_pending(d: *Display) c_int;
extern fn wl_proxy_marshal_array_flags(p: *Proxy, opcode: u32, iface: ?*const Interface, version: u32, flags: u32, args: ?[*]Arg) ?*Proxy;
extern fn wl_proxy_add_listener(p: *Proxy, listener: *const anyopaque, data: ?*anyopaque) c_int;
extern fn wl_proxy_destroy(p: *Proxy) void;
extern fn wl_proxy_get_version(p: *Proxy) u32;

extern const wl_registry_interface: Interface;
extern const wl_callback_interface: Interface;
extern const wl_keyboard_interface: Interface;
pub extern const wl_seat_interface: Interface;
pub extern const zwp_input_method_v1_interface: Interface;
pub extern const zwp_input_method_manager_v2_interface: Interface;
extern const zwp_input_method_v2_interface: Interface;
extern const zwp_input_method_keyboard_grab_v2_interface: Interface;
pub extern const zwp_virtual_keyboard_manager_v1_interface: Interface;
extern const zwp_virtual_keyboard_v1_interface: Interface;
pub extern const wl_compositor_interface: Interface;
extern const wl_surface_interface: Interface;
extern const wl_region_interface: Interface;
pub extern const wl_shm_interface: Interface;
extern const wl_shm_pool_interface: Interface;
extern const wl_buffer_interface: Interface;
pub extern const zwlr_layer_shell_v1_interface: Interface;
extern const zwlr_layer_surface_v1_interface: Interface;
pub extern const wp_viewporter_interface: Interface;
extern const wp_viewport_interface: Interface;
pub extern const wp_fractional_scale_manager_v1_interface: Interface;
extern const wp_fractional_scale_v1_interface: Interface;

fn request(p: *Proxy, opcode: u32, args: []const Arg) void {
    var copy: [5]Arg = undefined;
    @memcpy(copy[0..args.len], args);
    _ = wl_proxy_marshal_array_flags(p, opcode, null, wl_proxy_get_version(p), 0, &copy);
}

fn create(p: *Proxy, opcode: u32, iface: *const Interface, args: []const Arg) *Proxy {
    var copy: [6]Arg = undefined;
    @memcpy(copy[0..args.len], args);
    // Only fails when memory runs out.
    return wl_proxy_marshal_array_flags(p, opcode, iface, wl_proxy_get_version(p), 0, &copy) orelse @panic("out of memory");
}

fn destroy(p: *Proxy, opcode: u32) void {
    const DESTROY = 1;
    _ = wl_proxy_marshal_array_flags(p, opcode, null, wl_proxy_get_version(p), DESTROY, null);
}

/// `text` with the zero at the end that libwayland wants. Fits in `buf`.
pub fn string(buf: []u8, text: []const u8) [*:0]const u8 {
    @memcpy(buf[0..text.len], text);
    buf[text.len] = 0;
    return buf[0..text.len :0];
}

/// `listener` must outlive the object.
pub fn listen(p: *Proxy, listener: *const anyopaque, data: ?*anyopaque) void {
    _ = wl_proxy_add_listener(p, listener, data);
}

pub const registry = struct {
    pub const Listener = extern struct {
        global: *const fn (?*anyopaque, *Proxy, u32, [*:0]const u8, u32) callconv(.c) void,
        global_remove: *const fn (?*anyopaque, *Proxy, u32) callconv(.c) void,
    };

    pub fn get(display: *Display) *Proxy {
        return create(@ptrCast(display), 1, &wl_registry_interface, &.{.{ .n = 0 }});
    }

    /// Everything here is used at version 1.
    pub fn bind(p: *Proxy, name: u32, iface: *const Interface) *Proxy {
        var args = [_]Arg{ .{ .u = name }, .{ .s = iface.name }, .{ .u = 1 }, .{ .n = 0 } };
        return wl_proxy_marshal_array_flags(p, 0, iface, 1, 0, &args) orelse @panic("out of memory");
    }

    /// Binds what the compositor just announced, if it is in `wanted`: pairs of
    /// a place to keep it and its interface. The first of a kind stays, as the
    /// first seat is the one people have.
    pub fn bindWanted(p: *Proxy, name: u32, interface: [*:0]const u8, wanted: anytype) void {
        inline for (wanted) |want| {
            if (want[0].* == null and std.mem.orderZ(u8, interface, want[1].name) == .eq) want[0].* = bind(p, name, want[1]);
        }
    }
};

/// Tells when the compositor has handled everything sent so far.
pub const callback = struct {
    pub const Listener = extern struct {
        done: *const fn (?*anyopaque, *Proxy, u32) callconv(.c) void,
    };

    pub fn sync(display: *Display) *Proxy {
        return create(@ptrCast(display), 0, &wl_callback_interface, &.{.{ .n = 0 }});
    }

    pub fn free(p: *Proxy) void {
        wl_proxy_destroy(p);
    }
};

pub const input_method = struct {
    pub const Listener = extern struct {
        activate: *const fn (?*anyopaque, *Proxy) callconv(.c) void,
        deactivate: *const fn (?*anyopaque, *Proxy) callconv(.c) void,
        surrounding_text: *const fn (?*anyopaque, *Proxy, [*:0]const u8, u32, u32) callconv(.c) void,
        text_change_cause: *const fn (?*anyopaque, *Proxy, u32) callconv(.c) void,
        content_type: *const fn (?*anyopaque, *Proxy, u32, u32) callconv(.c) void,
        done: *const fn (?*anyopaque, *Proxy) callconv(.c) void,
        unavailable: *const fn (?*anyopaque, *Proxy) callconv(.c) void,
    };

    pub fn get(manager: *Proxy, seat: *Proxy) *Proxy {
        return create(manager, 0, &zwp_input_method_v2_interface, &.{ .{ .o = seat }, .{ .n = 0 } });
    }

    pub fn commitString(p: *Proxy, text: [*:0]const u8) void {
        request(p, 0, &.{.{ .s = text }});
    }

    pub fn setPreedit(p: *Proxy, text: [*:0]const u8, caret: i32) void {
        request(p, 1, &.{ .{ .s = text }, .{ .i = caret }, .{ .i = caret } });
    }

    pub fn commit(p: *Proxy, serial: u32) void {
        request(p, 3, &.{.{ .u = serial }});
    }

    pub fn grabKeyboard(p: *Proxy) *Proxy {
        return create(p, 5, &zwp_input_method_keyboard_grab_v2_interface, &.{.{ .n = 0 }});
    }

    pub fn free(p: *Proxy) void {
        destroy(p, 6);
    }
};

pub const keyboard_grab = struct {
    pub const Listener = extern struct {
        keymap: *const fn (?*anyopaque, *Proxy, u32, i32, u32) callconv(.c) void,
        key: *const fn (?*anyopaque, *Proxy, u32, u32, u32, u32) callconv(.c) void,
        modifiers: *const fn (?*anyopaque, *Proxy, u32, u32, u32, u32, u32) callconv(.c) void,
        repeat_info: *const fn (?*anyopaque, *Proxy, i32, i32) callconv(.c) void,
    };

    /// Gives the keyboard back. Keys that are on their way still arrive, until
    /// the compositor has handled this. `free` it then.
    pub fn release(p: *Proxy) void {
        request(p, 0, &.{});
    }

    pub fn free(p: *Proxy) void {
        wl_proxy_destroy(p);
    }
};

pub const keyboard = struct {
    pub const Listener = extern struct {
        keymap: *const fn (?*anyopaque, *Proxy, u32, i32, u32) callconv(.c) void,
        enter: *const fn (?*anyopaque, *Proxy, u32, ?*Proxy, *anyopaque) callconv(.c) void,
        leave: *const fn (?*anyopaque, *Proxy, u32, ?*Proxy) callconv(.c) void,
        key: *const fn (?*anyopaque, *Proxy, u32, u32, u32, u32) callconv(.c) void,
        modifiers: *const fn (?*anyopaque, *Proxy, u32, u32, u32, u32, u32) callconv(.c) void,
        repeat_info: *const fn (?*anyopaque, *Proxy, i32, i32) callconv(.c) void,
    };

    /// An error on a keyboard of version 1 or 2. KWin makes newer ones.
    pub fn release(p: *Proxy) void {
        destroy(p, 0);
    }
};

pub const input_method_v1 = struct {
    pub const Listener = extern struct {
        activate: *const fn (?*anyopaque, *Proxy, *Proxy) callconv(.c) void,
        deactivate: *const fn (?*anyopaque, *Proxy, *Proxy) callconv(.c) void,
    };
};

/// `zwp_input_method_context_v1`: one text field.
pub const input_context = struct {
    pub const Listener = extern struct {
        surrounding_text: *const fn (?*anyopaque, *Proxy, [*:0]const u8, u32, u32) callconv(.c) void,
        reset: *const fn (?*anyopaque, *Proxy) callconv(.c) void,
        content_type: *const fn (?*anyopaque, *Proxy, u32, u32) callconv(.c) void,
        invoke_action: *const fn (?*anyopaque, *Proxy, u32, u32) callconv(.c) void,
        commit_state: *const fn (?*anyopaque, *Proxy, u32) callconv(.c) void,
        preferred_language: *const fn (?*anyopaque, *Proxy, [*:0]const u8) callconv(.c) void,
    };

    pub fn commitString(p: *Proxy, serial: u32, text: [*:0]const u8) void {
        request(p, 1, &.{ .{ .u = serial }, .{ .s = text } });
    }

    /// `text` is also what the compositor types if the field loses the focus.
    pub fn preeditString(p: *Proxy, serial: u32, text: [*:0]const u8) void {
        request(p, 2, &.{ .{ .u = serial }, .{ .s = text }, .{ .s = text } });
    }

    /// Belongs to the `preeditString` after it.
    pub fn preeditCursor(p: *Proxy, index: i32) void {
        request(p, 4, &.{.{ .i = index }});
    }

    pub fn grabKeyboard(p: *Proxy) *Proxy {
        return create(p, 9, &wl_keyboard_interface, &.{.{ .n = 0 }});
    }

    pub fn key(p: *Proxy, serial: u32, time: u32, code: u32, down: bool) void {
        request(p, 10, &.{ .{ .u = serial }, .{ .u = time }, .{ .u = code }, .{ .u = @intFromBool(down) } });
    }

    pub fn modifiers(p: *Proxy, serial: u32, depressed: u32, latched: u32, locked: u32, group: u32) void {
        request(p, 11, &.{ .{ .u = serial }, .{ .u = depressed }, .{ .u = latched }, .{ .u = locked }, .{ .u = group } });
    }

    pub fn free(p: *Proxy) void {
        destroy(p, 0);
    }
};

pub const virtual_keyboard = struct {
    pub fn get(manager: *Proxy, seat: *Proxy) *Proxy {
        return create(manager, 0, &zwp_virtual_keyboard_v1_interface, &.{ .{ .o = seat }, .{ .n = 0 } });
    }

    pub fn keymap(p: *Proxy, format: u32, fd: i32, size: u32) void {
        request(p, 0, &.{ .{ .u = format }, .{ .h = fd }, .{ .u = size } });
    }

    pub fn key(p: *Proxy, time: u32, code: u32, down: bool) void {
        request(p, 1, &.{ .{ .u = time }, .{ .u = code }, .{ .u = @intFromBool(down) } });
    }

    pub fn modifiers(p: *Proxy, depressed: u32, latched: u32, locked: u32, group: u32) void {
        request(p, 2, &.{ .{ .u = depressed }, .{ .u = latched }, .{ .u = locked }, .{ .u = group } });
    }

    pub fn free(p: *Proxy) void {
        destroy(p, 3);
    }
};

// For the sign on the screen.

pub const compositor = struct {
    pub fn createSurface(p: *Proxy) *Proxy {
        return create(p, 0, &wl_surface_interface, &.{.{ .n = 0 }});
    }

    /// Empty until something is added to it.
    pub fn createRegion(p: *Proxy) *Proxy {
        return create(p, 1, &wl_region_interface, &.{.{ .n = 0 }});
    }
};

pub const region = struct {
    pub fn free(p: *Proxy) void {
        destroy(p, 0);
    }
};

pub const surface = struct {
    pub fn free(p: *Proxy) void {
        destroy(p, 0);
    }

    pub fn attach(p: *Proxy, picture: *Proxy) void {
        request(p, 1, &.{ .{ .o = picture }, .{ .i = 0 }, .{ .i = 0 } });
    }

    pub fn damage(p: *Proxy, width: i32, height: i32) void {
        request(p, 2, &.{ .{ .i = 0 }, .{ .i = 0 }, .{ .i = width }, .{ .i = height } });
    }

    /// A `callback` for when it's time to draw the next one.
    pub fn frame(p: *Proxy) *Proxy {
        return create(p, 3, &wl_callback_interface, &.{.{ .n = 0 }});
    }

    /// Where it takes clicks.
    pub fn setInputRegion(p: *Proxy, where: *Proxy) void {
        request(p, 5, &.{.{ .o = where }});
    }

    pub fn commit(p: *Proxy) void {
        request(p, 6, &.{});
    }
};

pub const shm = struct {
    pub fn createPool(p: *Proxy, fd: i32, size: i32) *Proxy {
        return create(p, 0, &wl_shm_pool_interface, &.{ .{ .n = 0 }, .{ .h = fd }, .{ .i = size } });
    }

    /// A square picture at `offset` in the pool, with four bytes a pixel.
    pub fn createBuffer(pool: *Proxy, offset: i32, side: i32) *Proxy {
        const argb8888 = 0;
        return create(pool, 0, &wl_buffer_interface, &.{ .{ .n = 0 }, .{ .i = offset }, .{ .i = side }, .{ .i = side }, .{ .i = side * 4 }, .{ .u = argb8888 } });
    }

    pub fn freePool(pool: *Proxy) void {
        destroy(pool, 1);
    }
};

pub const buffer = struct {
    pub const Listener = extern struct {
        release: *const fn (?*anyopaque, *Proxy) callconv(.c) void,
    };

    pub fn free(p: *Proxy) void {
        destroy(p, 0);
    }
};

pub const layer_shell = struct {
    /// Above everything, on the screen that is in use.
    pub fn getLayerSurface(p: *Proxy, of: *Proxy, name: [*:0]const u8) *Proxy {
        const overlay = 3;
        return create(p, 0, &zwlr_layer_surface_v1_interface, &.{ .{ .n = 0 }, .{ .o = of }, .{ .o = null }, .{ .u = overlay }, .{ .s = name } });
    }
};

pub const layer_surface = struct {
    pub const Listener = extern struct {
        configure: *const fn (?*anyopaque, *Proxy, u32, u32, u32) callconv(.c) void,
        closed: *const fn (?*anyopaque, *Proxy) callconv(.c) void,
    };

    pub const bottom = 2;

    pub fn setSize(p: *Proxy, width: u32, height: u32) void {
        request(p, 0, &.{ .{ .u = width }, .{ .u = height } });
    }

    pub fn setAnchor(p: *Proxy, edges: u32) void {
        request(p, 1, &.{.{ .u = edges }});
    }

    pub fn setMargin(p: *Proxy, top: i32, right: i32, below: i32, left: i32) void {
        request(p, 3, &.{ .{ .i = top }, .{ .i = right }, .{ .i = below }, .{ .i = left } });
    }

    pub fn ackConfigure(p: *Proxy, serial: u32) void {
        request(p, 6, &.{.{ .u = serial }});
    }

    pub fn free(p: *Proxy) void {
        destroy(p, 7);
    }
};

pub const viewport = struct {
    pub fn get(viewporter: *Proxy, of: *Proxy) *Proxy {
        return create(viewporter, 1, &wp_viewport_interface, &.{ .{ .n = 0 }, .{ .o = of } });
    }

    /// How big it looks, whatever the size of its picture.
    pub fn setDestination(p: *Proxy, width: i32, height: i32) void {
        request(p, 2, &.{ .{ .i = width }, .{ .i = height } });
    }

    pub fn free(p: *Proxy) void {
        destroy(p, 0);
    }
};

pub const fractional_scale = struct {
    pub const Listener = extern struct {
        preferred_scale: *const fn (?*anyopaque, *Proxy, u32) callconv(.c) void,
    };

    pub fn get(manager: *Proxy, of: *Proxy) *Proxy {
        return create(manager, 1, &wp_fractional_scale_v1_interface, &.{ .{ .n = 0 }, .{ .o = of } });
    }

    pub fn free(p: *Proxy) void {
        destroy(p, 0);
    }
};
