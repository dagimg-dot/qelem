"""A stand-in for the desktop's tray. Waits for Qelem's icon, reads all of it,
clicks it and its menu, and prints what it saw as JSON. GLib checks that each
answer has the right types."""
import json, sys, time

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

WATCHER = "org.kde.StatusNotifierWatcher"
ITEM = "org.kde.StatusNotifierItem"
MENU = "com.canonical.dbusmenu"
XML = f"""<node><interface name="{WATCHER}">
  <method name="RegisterStatusNotifierItem"><arg type="s" direction="in"/></method>
</interface></node>"""

bus = Gio.bus_get_sync(Gio.BusType.SESSION)
seen = {"signals": []}
icon = []


def on_register(_, sender, path, interface, method, arguments, call):
    icon[:] = [sender, arguments.unpack()[0]]
    call.return_value(None)


def wait(check, what):
    end = time.time() + 5
    while not check():
        if time.time() > end:
            sys.exit("the tray waited too long for " + what)
        GLib.MainContext.default().iteration(False)
        time.sleep(0.005)


def ask(path, interface, method, arguments, answer):
    return bus.call_sync(icon[0], path, interface, method, arguments, GLib.VariantType(answer), 0, 2000).unpack()


def look():
    """What the icon says about itself, with the pictures shortened."""
    items = ask(icon[1], "org.freedesktop.DBus.Properties", "GetAll", GLib.Variant("(s)", (ITEM,)), "(a{sv})")[0]
    items["IconPixmap"] = [(w, h, len(argb) == w * h * 4, sum(argb[0::4])) for w, h, argb in items["IconPixmap"]]
    items["rows"] = ask(items["Menu"], MENU, "GetLayout", GLib.Variant("(iias)", (0, 1, [])), "(u(ia{sv}av))")[1][2]
    return items


def after(action, name):
    seen["signals"].clear()
    action()
    wait(lambda: "NewIcon" in seen["signals"] and "LayoutUpdated" in seen["signals"], name)
    seen[name] = look()


bus.register_object("/StatusNotifierWatcher", Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], on_register, None, None)
Gio.bus_own_name_on_connection(bus, WATCHER, 0, None, None)
for interface in (ITEM, MENU):
    bus.signal_subscribe(None, interface, None, None, None, 0, lambda *a: seen["signals"].append(a[4]))

wait(lambda: icon, "the icon")
seen["start"] = look()
one = ask(icon[1], "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (ITEM, "Title")), "(v)")
assert one == ("Qelem",), one
after(lambda: ask(icon[1], ITEM, "Activate", GLib.Variant("(ii)", (0, 0)), "()"), "clicked")
for row, name in ((1, "chosen"), (4, "power-geez"), (3, "default")):
    after(lambda: ask(seen["start"]["Menu"], MENU, "Event", GLib.Variant("(isvu)", (row, "clicked", GLib.Variant("i", 0), 0)), "()"), name)
del seen["signals"]
print(json.dumps(seen))
