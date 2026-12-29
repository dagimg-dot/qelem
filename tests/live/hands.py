"""Ways to press keys and click, one for each kind of desktop. Each acts like a
keyboard that was plugged in: the desktop can't tell the difference."""
import ctypes, ctypes.util, os, socket, struct, time


class X11:
    """For an X screen, and a desktop that runs in a window on one."""

    def __init__(self, display):
        self.x11 = ctypes.CDLL(ctypes.util.find_library("X11") or "libX11.so.6")
        self.x11.XOpenDisplay.restype = ctypes.c_void_p
        self.xtst = ctypes.CDLL(os.environ.get("XTST") or ctypes.util.find_library("Xtst") or "libXtst.so.6")
        self.display = ctypes.c_void_p(self.x11.XOpenDisplay(display.encode()))

    def focus(self):
        """Without a window manager nobody gives the desktop's window the
        keyboard. Returns whether there was a window on screen."""
        root, parent, children, count = ctypes.c_ulong(), ctypes.c_ulong(), ctypes.POINTER(ctypes.c_ulong)(), ctypes.c_uint()
        self.x11.XDefaultRootWindow.restype = ctypes.c_ulong
        top = ctypes.c_ulong(self.x11.XDefaultRootWindow(self.display))
        self.x11.XQueryTree(self.display, top, ctypes.byref(root), ctypes.byref(parent), ctypes.byref(children), ctypes.byref(count))
        found = False
        for window in [ctypes.c_ulong(children[i]) for i in range(count.value)]:
            # X ends the program if the window isn't on screen yet. That is
            # `map_state` in XWindowAttributes, and 2 means it is.
            attributes = (ctypes.c_int * 64)()
            self.x11.XGetWindowAttributes(self.display, window, attributes)
            if attributes[23] == 2:
                self.x11.XSetInputFocus(self.display, window, 2, 0)
                found = True
        self.x11.XSync(self.display, 0)
        return found

    def repeat(self, delay, interval):
        """How held keys repeat, in milliseconds."""
        every_keyboard = 0x100
        self.x11.XkbSetAutoRepeatRate(self.display, every_keyboard, delay, interval)
        self.x11.XFlush(self.display)

    def picture(self, x, y, width, height):
        """What is on the screen there: four bytes for each pixel."""
        self.x11.XGetImage.restype = ctypes.c_void_p
        everything, by_pixel = ctypes.c_ulong(-1), 2
        top = ctypes.c_ulong(self.x11.XDefaultRootWindow(self.display))
        image = self.x11.XGetImage(self.display, top, x, y, width, height, everything, by_pixel)
        # `data` in XImage, after four numbers.
        return ctypes.string_at(ctypes.cast(image + 16, ctypes.POINTER(ctypes.c_void_p))[0], width * height * 4)

    def key(self, code, down):
        self.xtst.XTestFakeKeyEvent(self.display, code + 8, int(down), 0)
        self.x11.XFlush(self.display)

    def move(self, x, y):
        self.xtst.XTestFakeMotionEvent(self.display, -1, int(x), int(y), 0)
        self.x11.XFlush(self.display)

    def button(self, down):
        self.xtst.XTestFakeButtonEvent(self.display, 1, int(down), 0)
        self.x11.XFlush(self.display)


class Wayland:
    """The bare Wayland socket, with what the compositor offers in `globals`."""

    def __init__(self, path):
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.socket.connect(path)
        self.globals = {}
        self.last = 3
        self.send(1, 1, struct.pack("I", 2))  # get_registry
        self.send(1, 0, struct.pack("I", 3))  # sync
        data, done = b"", False
        while not done:
            data += self.socket.recv(65536)
            at = 0
            while len(data) - at >= 8:
                object, head = struct.unpack_from("II", data, at)
                size, event = head >> 16, head & 0xFFFF
                if len(data) - at < size:
                    break
                if object == 2 and event == 0:
                    number, length = struct.unpack_from("II", data, at + 8)
                    self.globals[data[at + 16 : at + 15 + length].decode()] = number
                done |= object == 3
                at += size
            data = data[at:]

    def new(self):
        self.last += 1
        return self.last

    def bind(self, name, version):
        object = self.new()
        self.send(2, 0, struct.pack("I", self.globals[name]) + self.string(name) + struct.pack("II", version, object))
        return object

    def string(self, text):
        data = text.encode() + b"\0"
        return struct.pack("I", len(data)) + data + b"\0" * (-len(data) % 4)

    def send(self, object, request, body, fds=()):
        socket.send_fds(self.socket, [struct.pack("II", object, (len(body) + 8) << 16 | request) + body], fds)


class KWin(Wayland):
    """KDE's fake-input protocol."""

    def __init__(self, path):
        super().__init__(path)
        self.input = self.bind("org_kde_kwin_fake_input", 4)
        self.send(self.input, 0, self.string("qelem") + self.string("test"))

    def key(self, code, down):
        self.send(self.input, 10, struct.pack("II", code, int(down)))

    def move(self, x, y):
        self.send(self.input, 9, struct.pack("ii", int(x * 256), int(y * 256)))

    def button(self, down):
        self.send(self.input, 2, struct.pack("II", 0x110, int(down)))

    def picture(self, bus, x, y, width, height):
        """What is on the screen there. Only for programs that KDE knows, see
        `install_for_kwin`."""
        import gi

        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib

        flags = Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION
        connection = Gio.DBusConnection.new_for_address_sync(bus, flags)
        read, write = os.pipe()
        area = GLib.Variant("(iiuua{sv}h)", (x, y, width, height, {}, 0))
        connection.call_with_unix_fd_list_sync("org.kde.KWin", "/org/kde/KWin/ScreenShot2", "org.kde.KWin.ScreenShot2", "CaptureArea",
                                               area, None, 0, 3000, Gio.UnixFDList.new_from_array([write]))
        with open(read, "rb") as file:
            return file.read(width * height * 4)


class Outer(Wayland):
    """For a desktop that runs in a window of labwc. That gets a virtual keyboard
    and mouse, and passes on what they do like that of any other."""

    MODIFIERS = {42: 1, 29: 4, 56: 8, 125: 64}

    def __init__(self, path, size):
        super().__init__(path)
        self.size, self.held = size, 0
        seat = self.bind("wl_seat", 1)
        keyboards = self.bind("zwp_virtual_keyboard_manager_v1", 1)
        pointers = self.bind("zwlr_virtual_pointer_manager_v1", 1)
        self.keyboard, self.pointer = self.new(), self.new()
        self.send(keyboards, 0, struct.pack("II", seat, self.keyboard))
        self.send(pointers, 0, struct.pack("II", seat, self.pointer))

        xkb = ctypes.CDLL("libxkbcommon.so.0")
        for name in ("xkb_context_new", "xkb_keymap_new_from_names", "xkb_keymap_get_as_string"):
            getattr(xkb, name).restype = ctypes.c_void_p
        context = ctypes.c_void_p(xkb.xkb_context_new(0))
        keymap = ctypes.c_void_p(xkb.xkb_keymap_new_from_names(context, None, 0))
        text = ctypes.string_at(xkb.xkb_keymap_get_as_string(keymap, 1)) + b"\0"
        fd = os.memfd_create("keymap")
        os.write(fd, text)
        self.send(self.keyboard, 0, struct.pack("II", 1, len(text)), [fd])

    def time(self):
        return int(time.monotonic() * 1000) & 0xFFFFFFFF

    def key(self, code, down):
        self.send(self.keyboard, 1, struct.pack("III", self.time(), code, int(down)))
        if bit := self.MODIFIERS.get(code):
            self.held = self.held | bit if down else self.held & ~bit
            self.send(self.keyboard, 2, struct.pack("IIII", self.held, 0, 0, 0))

    def move(self, x, y):
        self.send(self.pointer, 1, struct.pack("IIIII", self.time(), int(x), int(y), *self.size))
        self.send(self.pointer, 4, b"")

    def button(self, down):
        self.send(self.pointer, 2, struct.pack("III", self.time(), 0x110, int(down)))
        self.send(self.pointer, 4, b"")


class Gnome:
    """What GNOME's remote desktop uses."""

    def __init__(self, address):
        from gi.repository import Gio, GLib

        self.GLib = GLib
        flags = Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION
        self.bus = Gio.DBusConnection.new_for_address_sync(address, flags, None, None)
        name = "org.gnome.Mutter.RemoteDesktop"
        self.session = self.call(name, "/org/gnome/Mutter/RemoteDesktop", name, "CreateSession", None)[0]
        self.call(name, self.session, name + ".Session", "Start", None)
        # The mouse appears when it is first used, and misses that first move.
        self.move(700, 700)

    def call(self, name, path, interface, method, body):
        return self.bus.call_sync(name, path, interface, method, body, None, 0, 5000, None).unpack()

    def run(self, code):
        """Runs JavaScript inside GNOME Shell."""
        return self.call("org.gnome.Shell", "/org/gnome/Shell", "org.gnome.Shell", "Eval", self.GLib.Variant("(s)", (code,)))

    def notify(self, method, kinds, *values):
        name = "org.gnome.Mutter.RemoteDesktop"
        self.call(name, self.session, name + ".Session", method, self.GLib.Variant(kinds, values))

    def key(self, code, down):
        self.notify("NotifyKeyboardKeycode", "(ub)", code, bool(down))

    def move(self, x, y):
        # Only relative moves work without a screen recording, so start from a
        # corner. Not the first one: that opens the overview.
        self.notify("NotifyPointerMotionRelative", "(dd)", 9000.0, 0.0)
        self.notify("NotifyPointerMotionRelative", "(dd)", 0.0, -9000.0)
        self.notify("NotifyPointerMotionRelative", "(dd)", x - 1279.0, float(y))

    def button(self, down):
        self.notify("NotifyPointerButton", "(ib)", 0x110, bool(down))
