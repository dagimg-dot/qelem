"""A window with a few text fields. Writes what is in them to a file after every change."""
import json, os, sys
import gi
gi.require_version("Gtk", "4.0")
from gi.repository import Gtk, GLib

OUT = sys.argv[1]


def build(app):
    window = Gtk.ApplicationWindow(application=app, default_width=600, default_height=400)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    fields = {
        "plain": Gtk.Entry(),
        "filled": Gtk.Entry(text="500"),
        "area": Gtk.TextView(vexpand=True, accepts_tab=False),
        "password": Gtk.PasswordEntry(),
    }
    pending = {}

    def text_of(widget):
        if isinstance(widget, Gtk.TextView):
            buffer = widget.get_buffer()
            return buffer.get_text(*buffer.get_bounds(), True)
        return widget.get_text()

    def save(*_):
        focus = window.get_focus()
        name = next((n for n, w in fields.items() if focus and (focus == w or focus.is_ancestor(w))), None)
        places = {}
        for n, w in fields.items():
            ok, box = w.compute_bounds(window)
            places[n] = [box.get_x() + box.get_width() / 2, box.get_y() + box.get_height() / 2]
        state = {"focus": name, "pending": pending.get(name, ""), "text": {n: text_of(w) for n, w in fields.items()}, "places": places}
        with open(OUT + ".new", "w") as file:
            json.dump(state, file)
        os.replace(OUT + ".new", OUT)

    for name, widget in fields.items():
        box.append(widget)
        inner = widget if isinstance(widget, Gtk.TextView) else widget.get_delegate()

        def changed(_, text, name=name):
            pending[name] = text
            save()

        inner.connect("preedit-changed", changed)
        (widget.get_buffer() if isinstance(widget, Gtk.TextView) else widget).connect("changed", save)

    window.connect("notify::focus-widget", save)
    window.set_child(box)
    window.fullscreen()
    window.present()
    fields["plain"].grab_focus()
    GLib.idle_add(save)
    GLib.timeout_add(300, save)


app = Gtk.Application(application_id="org.jd.QelemProbe")
app.connect("activate", build)
app.run([])
