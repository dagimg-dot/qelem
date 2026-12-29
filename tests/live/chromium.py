"""The same window as probe.py, but in Chromium. Electron apps are built on it.
The page tells a small server on this machine what is in its fields."""
import http.server, os, subprocess, sys, tempfile

OUT = sys.argv[1]

PAGE = """<!doctype html><meta charset="utf-8"><title>Qelem test</title>
<style>input, textarea { display: block; width: 90%; height: 40px; font-size: 20px }</style>
<input id="plain" autofocus><input id="filled" value="500"><textarea id="area"></textarea><input id="password" type="password">
<script>
const fields = [...document.querySelectorAll("input, textarea")];
let composing = null, turn = 0;

function save() {
  const text = {}, places = {};
  for (const f of fields) {
    // Chromium counts the unfinished letter as text. GTK doesn't.
    const c = composing && composing.field === f ? composing : null;
    text[f.id] = c ? f.value.slice(0, c.at) + f.value.slice(c.at + c.text.length) : f.value;
    const box = f.getBoundingClientRect();
    places[f.id] = [box.x + box.width / 2, box.y + box.height / 2];
  }
  const focus = document.hasFocus() && fields.includes(document.activeElement) ? document.activeElement.id : null;
  const pending = composing && composing.field.id === focus ? composing.text : "";
  navigator.sendBeacon("/" + ++turn, JSON.stringify({ focus, pending, text, places }));
}

for (const f of fields) {
  f.addEventListener("compositionstart", () => { composing = { field: f, at: f.selectionStart, text: "" }; });
  f.addEventListener("compositionupdate", e => { composing.text = e.data; });
  f.addEventListener("compositionend", () => { composing = null; setTimeout(save); });
  f.addEventListener("input", save);
  f.addEventListener("focus", save);
}
setInterval(save, 200);
</script>"""

last = 0


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        self.wfile.write(PAGE.encode())

    def do_POST(self):
        global last
        body = self.rfile.read(int(self.headers["Content-Length"]))
        self.send_response(204)
        self.end_headers()
        turn = int(self.path[1:])
        if turn > last:
            last = turn
            with open(OUT + ".new", "wb") as file:
                file.write(body)
            os.replace(OUT + ".new", OUT)

    def log_message(self, *_):
        pass


server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
subprocess.Popen([
    "chromium", "--user-data-dir=" + tempfile.mkdtemp(dir=os.path.dirname(OUT)), "--kiosk", "--no-first-run", "--password-store=basic",
    "--disable-gpu", "--disable-background-networking", "--disable-component-update", "--ozone-platform=wayland",
    "--enable-wayland-ime", "--wayland-text-input-version=3", f"http://127.0.0.1:{server.server_port}/",
])
server.serve_forever()
