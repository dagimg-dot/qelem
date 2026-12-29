"""The window of probe.py in GTK 3. IBus's part for GTK 3 comes with it, the one
for GTK 4 doesn't."""
import json, os, sys
import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk, GLib

OUT = sys.argv[1]

window = Gtk.Window(default_width=1280, default_height=800)
box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
fields = {
    "plain": Gtk.Entry(),
    "filled": Gtk.Entry(text="500"),
    "area": Gtk.TextView(vexpand=True, accepts_tab=False),
    "password": Gtk.Entry(visibility=False, input_purpose=Gtk.InputPurpose.PASSWORD),
}
pending = {}


def text_of(widget):
    if isinstance(widget, Gtk.TextView):
        buffer = widget.get_buffer()
        return buffer.get_text(*buffer.get_bounds(), True)
    return widget.get_text()


def save(*_):
    focus = window.get_focus()
    name = next((n for n, w in fields.items() if focus == w), None)
    places = {}
    for n, w in fields.items():
        x, y = w.translate_coordinates(window, 0, 0) or (0, 0)
        places[n] = [x + w.get_allocated_width() / 2, y + w.get_allocated_height() / 2]
    state = {"focus": name, "pending": pending.get(name, ""), "text": {n: text_of(w) for n, w in fields.items()}, "places": places}
    with open(OUT + ".new", "w") as file:
        json.dump(state, file)
    os.replace(OUT + ".new", OUT)
    return True


for name, widget in fields.items():
    box.add(widget)

    def changed(_, text, name=name):
        pending[name] = text
        save()

    widget.connect("preedit-changed", changed)
    (widget.get_buffer() if isinstance(widget, Gtk.TextView) else widget).connect("changed", save)

# The signal comes before the focus has moved.
window.connect("set-focus", lambda *_: GLib.idle_add(lambda: save() and False))
window.add(box)
window.show_all()
fields["plain"].grab_focus()
GLib.timeout_add(300, save)
Gtk.main()
