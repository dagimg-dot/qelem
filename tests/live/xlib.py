"""An old X11 app: a bare window that knows no toolkit and hears from keyboards
through XIM. Writes what was typed to a file."""
import ctypes, json, os, sys

KEY_PRESS, FOCUS_IN = 2, 9
WATCHED = ctypes.c_long(1 | 1 << 21)  # keys and focus
NOTHING_SHOWN = ctypes.c_long(0x8 | 0x400)  # the pending letter isn't drawn here

ctypes.CDLL(None).setlocale(6, b"C.UTF-8")
x11 = ctypes.CDLL("libX11.so.6")
for name in ("XOpenDisplay", "XOpenIM", "XCreateIC"):
    getattr(x11, name).restype = ctypes.c_void_p
for name in ("XDefaultRootWindow", "XCreateSimpleWindow"):
    getattr(x11, name).restype = ctypes.c_ulong

x11.XSetLocaleModifiers(b"")
display = ctypes.c_void_p(x11.XOpenDisplay(None))
root = ctypes.c_ulong(x11.XDefaultRootWindow(display))
window = ctypes.c_ulong(x11.XCreateSimpleWindow(display, root, 0, 0, 1280, 800, 0, ctypes.c_ulong(0), ctypes.c_ulong(0)))
method = ctypes.c_void_p(x11.XOpenIM(display, None, None, None))
context = ctypes.c_void_p(x11.XCreateIC(method, b"inputStyle", NOTHING_SHOWN, b"clientWindow", window, b"focusWindow", window, None))
x11.XSelectInput(display, window, WATCHED)
x11.XMapWindow(display, window)
x11.XFlush(display)

text, focus = "", False
event = (ctypes.c_long * 24)()
buffer = ctypes.create_string_buffer(256)
while True:
    with open(sys.argv[1] + ".new", "w") as file:
        json.dump({"focus": focus, "text": text}, file)
    os.replace(sys.argv[1] + ".new", sys.argv[1])

    x11.XNextEvent(display, event)
    if x11.XFilterEvent(event, ctypes.c_ulong(0)):
        continue
    kind = ctypes.cast(event, ctypes.POINTER(ctypes.c_int))[0]
    if kind == FOCUS_IN:
        x11.XSetICFocus(context)
        focus = True
    if kind == KEY_PRESS:
        length = x11.Xutf8LookupString(context, event, buffer, 255, None, ctypes.byref(ctypes.c_int()))
        text += buffer.raw[:length].decode()
