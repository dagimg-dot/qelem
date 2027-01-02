"""A private desktop: starts one, presses its keys and reads what arrives in a
text field. It gets its own invisible screen, folders, settings and D-Bus, so it
can't reach the one it is started from."""
import glob, json, os, shutil, signal, subprocess, sys, tempfile, time

import hands

HERE = os.path.dirname(os.path.abspath(__file__))
QELEM = os.path.abspath(os.environ.get("QELEM", HERE + "/../../zig-out/bin/qelem"))

CODES = dict(zip("1234567890-=", range(2, 14))) | dict(zip("qwertyuiop[]", range(16, 28)))
CODES |= dict(zip("asdfghjkl;'`", range(30, 42))) | dict(zip("\\zxcvbnm,./", range(43, 54))) | {" ": 57}
SHIFTED = dict(zip('!@#$%^&*()_+{}:"~|<>?', "1234567890-=[];'`\\,./"))
BACKSPACE, TAB, ENTER, CTRL, SHIFT, CAPS, SUPER, KP_ENTER = 14, 15, 28, 29, 42, 58, 125, 96

NIRI = """
input { keyboard { numlock; repeat-delay 300; repeat-rate 25; }; }
hotkey-overlay { skip-at-startup; }
animations { off; }
binds { Super+Space { spawn "%(qelem)s" "toggle"; }; }
"""

SWAY = """
input * {
    repeat_delay 300
    repeat_rate 25
    xkb_numlock enabled
}
bindsym Mod4+space exec %(qelem)s toggle
"""

LABWC = """<?xml version="1.0"?>
<labwc_config>
  <keyboard>
    <numlock>on</numlock>
    <repeatRate>25</repeatRate>
    <repeatDelay>300</repeatDelay>
    <keybind key="W-space"><action name="Execute" command="%(qelem)s toggle"/></keybind>
  </keyboard>
</labwc_config>
"""

OUTER = """<?xml version="1.0"?>
<labwc_config>
  <windowRules><windowRule identifier="*"><action name="ToggleFullscreen"/></windowRule></windowRules>
</labwc_config>
"""

WAYFIRE = """
[core]
plugins = command
[workarounds]
enable_input_method_v2 = true
[input]
kb_repeat_delay = 300
kb_repeat_rate = 25
kb_numlock_default_state = true
[command]
binding_qelem = <super> KEY_SPACE
command_qelem = %(qelem)s toggle
"""

HYPRLAND = """
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.config({
    input = { kb_layout = "us", repeat_delay = 300, repeat_rate = 25, numlock_by_default = true },
    animations = { enabled = false },
    misc = { disable_hyprland_logo = true },
})
hl.bind("SUPER + space", hl.dsp.exec_cmd("%(qelem)s toggle"))
"""

COSMIC_KEYS = """{
    (modifiers: [Super], key: "space"): Spawn("%(qelem)s toggle"),
}
"""
COSMIC_XKB = """(rules: "", model: "", layout: "us", variant: "", options: None, repeat_delay: 300, repeat_rate: 25)
"""

GNOME = """[org/gnome/desktop/input-sources]
sources=[('xkb', 'us'), ('ibus', 'qelem')]

[org/gnome/desktop/peripherals/keyboard]
delay=uint32 300
repeat-interval=uint32 40

[org/gnome/shell]
welcome-dialog-last-shown-version='99'
"""

WLROOTS = {"WLR_BACKENDS": "x11", "WLR_RENDERER": "pixman"}

# What to start, its settings by file name, and what else it needs.
DESKTOPS = {
    "niri": (["niri", "-c", "%(dir)s/niri.kdl"], {"niri.kdl": NIRI}, {"XDG_CURRENT_DESKTOP": "niri"}),
    "sway": (["sway", "-c", "%(dir)s/sway.conf"], {"sway.conf": SWAY}, WLROOTS),
    "labwc": (["labwc", "-C", "%(dir)s/labwc"], {"labwc/rc.xml": LABWC}, WLROOTS),
    "wayfire": (["wayfire", "-c", "%(dir)s/wayfire.ini"], {"wayfire.ini": WAYFIRE}, WLROOTS),
    # Needs a graphics device, and a window of labwc to run in.
    "hyprland": (
        ["Hyprland", "-c", "%(dir)s/hyprland.lua"],
        {"hyprland.lua": HYPRLAND, "outer/rc.xml": OUTER},
        {"LIBGL_ALWAYS_SOFTWARE": "0", "XDG_CURRENT_DESKTOP": "Hyprland"},
    ),
    "cosmic": (
        ["cosmic-comp"],
        {
            "config/cosmic/com.system76.CosmicSettings.Shortcuts/v1/custom": COSMIC_KEYS,
            "config/cosmic/com.system76.CosmicComp/v1/xkb_config": COSMIC_XKB,
        },
        {"COSMIC_BACKEND": "winit", "XDG_CURRENT_DESKTOP": "COSMIC"},
    ),
    # No window manager: only an X screen, IBus and what a login sets for it.
    "x11": (
        ["ibus-daemon", "--xim"],
        {},
        {
            "XDG_SESSION_TYPE": "x11",
            "GSETTINGS_BACKEND": "keyfile",
            "GTK_IM_MODULE": "ibus",
            "QT_IM_MODULE": "ibus",
            "XMODIFIERS": "@im=ibus",
        },
    ),
    # These two start the keyboard by themselves, and draw on no screen at all.
    "kwin": (
        ["kwin_wayland", "--virtual", "--width", "1280", "--height", "800", "--no-lockscreen", "--inputmethod", "%(qelem)s"],
        {"config/kcminputrc": "[Keyboard]\nNumLock=0\nRepeatDelay=300\nRepeatRate=25\n"},
        {"XDG_CURRENT_DESKTOP": "KDE", "KWIN_WAYLAND_NO_PERMISSION_CHECKS": "1"},
    ),
    "gnome": (
        ["gnome-shell", "--unsafe-mode", "--wayland", "--headless", "--virtual-monitor", "1280x800"],
        {"config/glib-2.0/settings/keyfile": GNOME},
        {
            "XDG_CURRENT_DESKTOP": "GNOME",
            "XDG_SESSION_TYPE": "wayland",
            "GSETTINGS_BACKEND": "keyfile",
        },
    ),
}
STARTS_QELEM = ("kwin", "gnome", "x11")
# In these Qelem is a part of IBus.
USES_IBUS = ("gnome", "x11")

# In the order of the Tab key.
FIELDS = ("plain", "filled", "area", "password")


class Desk:
    def __init__(self, name):
        self.name = name
        self.dir = tempfile.mkdtemp(prefix="qelem-")
        self.started = []
        self.state = self.dir + "/state.json"
        os.makedirs(self.dir + "/run", 0o700)

        read, write = os.pipe()
        display = ""
        if name == "x11" or name not in STARTS_QELEM and name != "hyprland":
            self.start("xvfb", ["Xvfb", "-displayfd", str(write), "-screen", "0", "1280x800x24", "-nolisten", "tcp"], {}, pass_fds=[write])
            display = ":" + os.read(read, 16).decode().strip()
        self.start("dbus", ["dbus-daemon", "--session", "--nofork", "--print-address=" + str(write)], {}, pass_fds=[write])
        bus = ""
        while not bus.endswith("\n"):
            # What Xvfb wrote may end in a newline of its own.
            bus = (bus + os.read(read, 256).decode()).lstrip()
        bus = bus.strip()

        names = {"dir": self.dir, "qelem": QELEM, "display": display}
        command, files, more = DESKTOPS[name]
        for path, text in files.items():
            path = self.dir + "/" + path
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as file:
                file.write(text % names if "%(" in text else text)
        os.makedirs(self.dir + "/config", exist_ok=True)

        keep = ("PATH", "HOME", "LANG", "USER")
        self.env = {k: os.environ[k] for k in keep if k in os.environ} | {
            "DISPLAY": display,
            "DBUS_SESSION_BUS_ADDRESS": bus,
            # There is no system here, only this session.
            "DBUS_SYSTEM_BUS_ADDRESS": bus,
            "XDG_RUNTIME_DIR": self.dir + "/run",
            "XDG_CONFIG_HOME": self.dir + "/config",
            "LIBGL_ALWAYS_SOFTWARE": "1",
            "GSETTINGS_BACKEND": "memory",
            "NO_AT_BRIDGE": "1",
        } | {k: v % names if "%(" in v else v for k, v in more.items()}
        if name == "hyprland":
            os.chmod(self.dir + "/outer", 0o700)
            headless = {"WLR_BACKENDS": "headless", "WLR_LIBINPUT_NO_DEVICES": "1", "XDG_RUNTIME_DIR": self.dir + "/outer"}
            self.start("outer", ["labwc", "-C", self.dir + "/outer"], self.env | headless)
            outer = self.wait_for(lambda: glob.glob(self.dir + "/outer/wayland-*[0-9]"), "the outer labwc")[0]
            self.env["WAYLAND_DISPLAY"] = outer
        if name in USES_IBUS:
            self.install_for_ibus()
        if name == "kwin":
            # Without a graphics card KDE draws nothing.
            del self.env["LIBGL_ALWAYS_SOFTWARE"]
            self.install_for_kwin()
        self.desktop = self.start(name, [part % names for part in command], self.env)
        if name != "x11":
            self.env["WAYLAND_DISPLAY"] = os.path.basename(self.wait_for(lambda: glob.glob(self.dir + "/run/wayland-*[0-9]"), name)[0])
        if not display:
            del self.env["DISPLAY"]

        if name == "kwin":
            self.hands = hands.KWin(self.dir + "/run/" + self.env["WAYLAND_DISPLAY"])
        elif name == "hyprland":
            self.hands = hands.Outer(outer, (1280, 800))
        elif name == "gnome":
            self.hands = self.wait_for(lambda: self.gnome_hands(bus), "GNOME's remote desktop")
        elif name == "x11":
            self.hands = hands.X11(display)
            self.hands.repeat(300, 40)
            # IBus makes its own list when it starts for the first time.
            self.wait_for(lambda: "xkb:us::eng" in self.ibus_list("get"), "IBus's list of keyboards")
            self.ibus_list("set", "['xkb:us::eng', 'qelem']")
        else:
            self.hands = hands.X11(display)
            self.wait_for(self.hands.focus, "the desktop's window")

        self.qelem = None if name in STARTS_QELEM else self.start("qelem", [QELEM], self.env)
        self.start("probe", [sys.executable, HERE + "/" + os.environ.get("PROBE", "gtk3" if name == "x11" else "probe") + ".py", self.state], self.env)
        # On X11 only a window manager gives a window the keyboard.
        self.wait_for(lambda: (name != "x11" or self.hands.focus()) and self.read().get("focus") == "plain", "the test window")

        def key_arrives():
            # GNOME starts with its overview open, and that has a search field.
            if name == "gnome":
                self.hands.run("Main.activateWindow(global.get_window_actors()[0].meta_window); global.stage.set_key_focus(null)")
                time.sleep(0.5)
            self.tap(CODES["x"])
            time.sleep(0.2)
            return self.read()["text"]["plain"]

        self.wait_for(key_arrives, "a key to arrive")
        time.sleep(0.3)

    def kill_qelem(self):
        """A crash. Whoever started it starts it again."""
        if self.qelem:
            self.qelem.kill()
            self.qelem.wait()
        else:
            subprocess.run(["pkill", "-KILL", "-x", "qelem"], check=True)

    def revive_qelem(self):
        if self.qelem:
            self.qelem = self.start("qelem", [QELEM], self.env)
        time.sleep(0.4)

    def click(self, field):
        """The window fills the screen, so its places are the screen's."""
        x, y = self.read()["places"][field]
        self.hands.move(x, y)
        time.sleep(0.05)
        for down in (True, False):
            self.hands.button(down)
            time.sleep(0.02)

    def install_for_ibus(self):
        """What a package does. Only in a container: it changes the system."""
        assert os.path.exists("/.dockerenv"), "IBus is only tested in a container"
        with open(HERE + "/../../packaging/qelem.xml") as file:
            text = file.read().replace("/usr/bin/qelem", QELEM)
        with open("/usr/share/ibus/component/qelem.xml", "w") as file:
            file.write(text)
        subprocess.run(["ibus", "write-cache", "--system"], env=self.env, check=True)

    def ibus_list(self, verb, *value):
        """The keyboards that the user picked in IBus's settings."""
        command = ["gsettings", verb, "org.freedesktop.ibus.general", "preload-engines", *value]
        return subprocess.run(command, env=self.env, check=True, capture_output=True, text=True).stdout

    def use_layout(self, name):
        """As the user would: the command, or the desktop's list of keyboards."""
        if self.name not in USES_IBUS:
            return subprocess.run([QELEM, "layout", name], env=self.env, check=True, capture_output=True, text=True, timeout=5).stdout
        engine = "qelem" if name == "default" else "qelem-" + name
        if self.name == "x11":
            self.ibus_list("set", f"['xkb:us::eng', '{engine}']")
        else:
            sources = f"[('xkb', 'us'), ('ibus', '{engine}')]"
            subprocess.run(["gsettings", "set", "org.gnome.desktop.input-sources", "sources", sources], env=self.env, check=True)
        time.sleep(1)

    def install_for_kwin(self):
        """Lets this test take pictures of the screen."""
        self.env["XDG_DATA_HOME"] = self.dir + "/data"
        os.makedirs(self.dir + "/data/applications")
        with open(self.dir + "/data/applications/qelem-test.desktop", "w") as file:
            file.write(f"[Desktop Entry]\nType=Application\nName=Test\nExec={os.path.realpath(sys.executable)}\n"
                       "X-KDE-DBUS-Restricted-Interfaces=org.kde.KWin.ScreenShot2\n")

    def picture(self, *place):
        return self.hands.picture(self.env["DBUS_SESSION_BUS_ADDRESS"], *place) if self.name == "kwin" else self.hands.picture(*place)

    def gnome_hands(self, bus):
        try:
            return hands.Gnome(bus)
        except Exception:
            return None

    def start(self, name, command, env, **more):
        log = open(self.dir + "/" + name + ".log", "ab")
        process = subprocess.Popen(command, env=env or None, stdout=log, stderr=log, start_new_session=True, **more)
        self.started.append(process)
        return process

    def close(self):
        for process in reversed(self.started):
            for sign in (signal.SIGTERM, signal.SIGKILL):
                try:
                    os.killpg(process.pid, sign)
                    process.wait(2)
                    time.sleep(0.1)
                except (ProcessLookupError, subprocess.TimeoutExpired):
                    pass
        shutil.rmtree(self.dir, ignore_errors=True)

    def wait_for(self, check, what, seconds=15):
        end = time.time() + seconds
        while time.time() < end:
            if result := check():
                return result
            time.sleep(0.02)
        raise TimeoutError("waited too long for " + what)

    def read(self):
        try:
            with open(self.state) as file:
                return json.load(file)
        except FileNotFoundError:
            return {}

    def key(self, code, down):
        self.hands.key(code, down)

    def tap(self, code, *held, seconds=0.008):
        for other in held:
            self.key(other, True)
        self.key(code, True)
        time.sleep(seconds)
        self.key(code, False)
        for other in held:
            self.key(other, False)
        time.sleep(0.008)

    def type(self, text):
        for char in text:
            if char in SHIFTED:
                self.tap(CODES[SHIFTED[char]], SHIFT)
            elif char.isupper():
                self.tap(CODES[char.lower()], SHIFT)
            else:
                self.tap(CODES[char])

    def toggle(self):
        if self.name == "kwin":
            # Its shortcuts live in another program, which isn't running here.
            subprocess.run([QELEM, "toggle"], env=self.env, check=True)
        else:
            self.tap(CODES[" "], SUPER)
        # IBus is asked to switch, and then asks Qelem.
        time.sleep(0.5 if self.name in USES_IBUS else 0.15)

    def expect(self, field, text, pending=""):
        def right():
            state = self.read()
            return state["focus"] == field and state["text"][field] == text and state["pending"] == pending

        try:
            self.wait_for(right, "the text", 1.5)
        except TimeoutError:
            raise AssertionError(f"wanted {field}: {text!r} + {pending!r}, got {self.read()}") from None

    def go_to(self, field):
        for _ in range(FIELDS.index(field)):
            self.tap(TAB)

    def back_from(self, field):
        for _ in range(FIELDS.index(field)):
            self.tap(TAB, SHIFT)

    def clear(self):
        """Back to an empty first field, in English."""
        state = self.read()
        self.back_from(state["focus"])
        self.tap(CODES["a"], CTRL)
        self.tap(BACKSPACE)
        self.expect("plain", "")
