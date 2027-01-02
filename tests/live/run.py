"""Types into a private desktop and checks what arrives in a text field.

    run.py DESKTOP [TEST...]

A test that is named twice runs twice. Real key presses go in, the way a keyboard
would send them. `all.sh` runs every desktop in a container.

What it reads from the environment:

    QELEM=file         the program to test, instead of zig-out/bin/qelem
    PROBE=chromium     types into Chromium instead of a GTK window (GTK 3 on X11)
    PICTURES=folder    keeps pictures of the sign
    LOGS=1             prints what every program had to say
    XTST=file          where libXtst is, if it isn't installed
"""
import glob, json, os, subprocess, sys, tempfile, time

from desk import BACKSPACE, CAPS, CODES, CTRL, ENTER, HERE, KP_ENTER, QELEM, SHIFT, STARTS_QELEM, TAB, USES_IBUS, Desk


def english(desk):
    desk.type("Hello, World.")
    desk.expect("plain", "Hello, World.")


def words(desk):
    desk.toggle()
    desk.type("selam")
    desk.expect("plain", "ሰላ", "ም")
    desk.type(" nachu ameseginalehu. luaalawinet meSHef ")
    desk.expect("plain", "ሰላም ናችሁ አመሰጊናለሁ። ሉዓላዊነት መጽሐፍ ")
    desk.toggle()
    desk.type("ok")
    desk.expect("plain", "ሰላም ናችሁ አመሰጊናለሁ። ሉዓላዊነት መጽሐፍ ok")


def caps_lock(desk):
    """The default layout types the same with it on."""
    desk.toggle()
    desk.tap(CAPS)
    desk.type("selam ")
    desk.tap(CAPS)
    desk.expect("plain", "ሰላም ")
    desk.toggle()


def power_geez(desk):
    desk.use_layout("power-geez")
    desk.toggle()
    desk.type("slame nwe:: ")
    desk.expect("plain", "ሰላም ነው። ")
    # Turning Caps Lock off again leaves the letter unfinished.
    desk.tap(CAPS)
    desk.type("s")
    desk.tap(CAPS)
    desk.expect("plain", "ሰላም ነው። ", "ሸ")
    desk.type("ero ")
    desk.tap(CAPS)
    desk.type("shwaTkwa ")
    desk.tap(CAPS)
    desk.expect("plain", "ሰላም ነው። ሽሮ ሿፀኳ ")

    # Another field, and then off and on, give the keyboard back in between.
    desk.tap(TAB)
    desk.tap(TAB, SHIFT)
    time.sleep(0.1)
    desk.tap(CODES["a"], CTRL)
    desk.type("le ")
    desk.expect("plain", "ል ")
    desk.toggle()
    desk.toggle()
    desk.type("l ")
    desk.expect("plain", "ል ለ ")
    desk.toggle()

    desk.use_layout("default")
    desk.toggle()
    desk.type("l ")
    desk.expect("plain", "ል ለ ል ")
    desk.toggle()


def layout_is_kept(desk):
    """It changes at once, finishes the letter, and is still there after a restart."""
    in_the_way = desk.dir + "/config/qelem/layout"
    if os.path.exists(in_the_way):
        os.remove(in_the_way)
    os.makedirs(in_the_way)
    failed = subprocess.run([QELEM, "layout", "power-geez"], env=desk.env, capture_output=True, text=True, timeout=5)
    os.rmdir(in_the_way)
    assert failed.returncode == 1 and "can't save" in failed.stderr, failed

    desk.toggle()
    desk.type("l")
    desk.use_layout("power-geez")
    desk.type("l")
    desk.expect("plain", "ል", "ለ")
    desk.type(" ")
    desk.toggle()
    desk.kill_qelem()
    time.sleep(0.5)
    desk.revive_qelem()
    assert "* power-geez" in ask(desk, "layout"), ask(desk, "layout")
    desk.toggle()
    desk.type("l ")
    desk.expect("plain", "ልለ ለ ")
    desk.toggle()
    desk.use_layout("default")


def switching_finishes_the_letter(desk):
    desk.toggle()
    desk.type("l")
    desk.expect("plain", "", "ል")
    desk.toggle()
    desk.expect("plain", "ል")
    desk.type("a")
    desk.expect("plain", "ልa")


def backspace(desk):
    desk.toggle()
    desk.type("sela")
    desk.tap(BACKSPACE)
    desk.expect("plain", "ሰ", "ል")
    desk.tap(BACKSPACE)
    desk.expect("plain", "ሰ")
    desk.tap(BACKSPACE)
    desk.expect("plain", "")
    desk.toggle()


def held_backspace(desk):
    desk.toggle()
    desk.type("selamselamselamselam")
    desk.tap(BACKSPACE, seconds=1.2)
    desk.expect("plain", "")
    desk.type("l ")
    time.sleep(0.5)
    desk.expect("plain", "ል ")
    desk.toggle()


def held_letter(desk):
    desk.toggle()
    desk.tap(CODES["l"], seconds=0.62)
    time.sleep(0.3)
    count = len(desk.read()["text"]["plain"])
    assert 5 <= count <= 11, f"holding l for 0.6 s typed {count} letters"
    desk.type("a ")
    desk.expect("plain", "ል" * count + "ላ ")
    desk.toggle()


def filled_field_stays(desk):
    desk.toggle()
    desk.tap(TAB)
    desk.expect("filled", "500")
    time.sleep(0.3)
    desk.expect("filled", "500")
    desk.type("l")
    # GTK 3 keeps what was selected until the letter is finished.
    desk.expect("filled", "500" if desk.name == "x11" else "", "ል")
    desk.type("a ")
    desk.expect("filled", "ላ ")
    desk.toggle()
    desk.tap(CODES["a"], CTRL)
    desk.type("500")


def quick_tabs(desk):
    """A quick Tab once left the key stuck, and it repeated forever."""
    desk.toggle()
    for seconds in (0.003, 0.003, 0.02, 0.001):
        desk.tap(TAB, seconds=seconds)
        time.sleep(0.05)
    focus = desk.read()["focus"]
    time.sleep(1)
    assert desk.read()["focus"] == focus, "Tab got stuck"
    desk.toggle()
    while desk.read()["focus"] != "plain":
        desk.tap(TAB)
        time.sleep(0.1)


def letter_stays_behind(desk):
    desk.toggle()
    desk.type("l")
    desk.tap(TAB)
    desk.tap(TAB, SHIFT)
    desk.expect("plain", "ል")
    desk.type("a ")
    time.sleep(0.2)
    text = desk.read()["text"]["plain"]
    assert text in ("አ ", "ልአ "), text
    desk.toggle()


def clicking_away(desk):
    """An unfinished letter must not turn up in the next field."""
    desk.toggle()
    desk.type("selam")
    desk.expect("plain", "ሰላ", "ም")
    desk.click("area")
    time.sleep(0.2)
    desk.type("la ")
    desk.expect("area", "ላ ")
    print("      left behind: " + repr(desk.read()["text"]["plain"]))
    desk.tap(CODES["a"], CTRL)
    desk.tap(BACKSPACE)
    desk.toggle()


def keys_while_the_focus_moves(desk):
    """No key gets lost between two fields, whichever of them it lands in."""
    desk.toggle()
    for _ in range(8):
        desk.go_to("area")
        time.sleep(0.05)
        desk.type("la ")
        desk.expect("area", "ላ ")
        desk.tap(CODES["a"], CTRL)
        desk.tap(BACKSPACE)
        desk.back_from("area")
        time.sleep(0.05)
        desk.type("l")
        desk.tap(TAB)
        desk.tap(TAB, SHIFT)
        desk.type("a ")
        desk.wait_for(lambda: desk.read()["text"]["plain"] in ("አ ", "ልአ "), "a letter typed right after Shift+Tab: " + str(desk.read()), 1)
        desk.tap(CODES["a"], CTRL)
        desk.tap(BACKSPACE)
    desk.toggle()


def password(desk):
    desk.toggle()
    desk.go_to("password")
    time.sleep(0.1)
    desk.type("selam'")
    desk.expect("password", "selam'")
    desk.tap(CODES["a"], CTRL)
    desk.tap(BACKSPACE)
    desk.back_from("password")
    # GNOME takes its keyboards away in a password field, and is slow to bring
    # them back.
    time.sleep(1 if desk.name == "gnome" else 0.05)
    desk.type("la ")
    desk.expect("plain", "ላ ")
    desk.toggle()


def shortcuts(desk):
    desk.toggle()
    desk.type("selam")
    desk.tap(CODES["a"], CTRL)
    desk.expect("plain", "ሰላም")
    desk.tap(CODES["c"], CTRL)
    desk.tap(BACKSPACE)
    desk.expect("plain", "")
    desk.tap(CODES["v"], CTRL)
    desk.expect("plain", "ሰላም")
    desk.toggle()


def instant_shortcuts(desk):
    """Programs press a shortcut and let go of it in no time."""
    desk.toggle()
    for _ in range(10):
        desk.type("la")
        for code, down in ((CTRL, True), (CODES["a"], True), (CODES["a"], False), (CTRL, False)):
            desk.key(code, down)
        time.sleep(0.05)
        desk.tap(BACKSPACE)
        desk.expect("plain", "")
        desk.tap(TAB)
        for code, down in ((SHIFT, True), (TAB, True), (TAB, False), (SHIFT, False)):
            desk.key(code, down)
        time.sleep(0.05)
        assert desk.read()["focus"] == "plain", desk.read()["focus"]
    desk.type("sela ")
    desk.expect("plain", "ሰላ ")
    desk.toggle()


def enter_after_letter(desk):
    desk.toggle()
    desk.go_to("area")
    # The next field needs a moment before it takes Amharic.
    time.sleep(0.05)
    desk.type("l")
    desk.tap(ENTER)
    desk.type("l")
    desk.tap(KP_ENTER)
    desk.type("la ")
    desk.expect("area", "ል\nል\nላ ")
    desk.tap(CODES["a"], CTRL)
    desk.tap(BACKSPACE)
    desk.toggle()


def fast_typing(desk):
    """Keys overlap when people type fast."""
    desk.toggle()
    codes = [CODES[char] for char in "selamnewenasra " * 6]
    for code, following in zip(codes, codes[1:] + [None]):
        desk.key(code, True)
        time.sleep(0.004)
        if following != code:
            time.sleep(0.002)
        desk.key(code, False)
    desk.expect("plain", "ሰላምነወናስራ " * 6)
    desk.toggle()


def many_switches(desk):
    for _ in range(20):
        desk.toggle()
    desk.type("ok")
    desk.expect("plain", "ok")


def killed(desk):
    """English has to work at once, even with a key down."""
    desk.toggle()
    desk.type("l")
    desk.key(CODES["s"], True)
    time.sleep(0.03)
    desk.kill_qelem()
    desk.key(CODES["s"], False)
    time.sleep(0.6)
    # The unfinished letter may be typed or dropped, now or with the next key.
    desk.type("ok")
    right = lambda: desk.read()["text"]["plain"] in ("ልok", "ልስok") and desk.read()["pending"] == ""
    desk.wait_for(right, "ok after the crash, but got " + str(desk.read()), 1.5)
    desk.revive_qelem()


def second_one_waits(desk):
    """The compositor takes one input method. Whichever that is, no key gets
    lost, and the other one takes over when it leaves."""
    other = dict(desk.env, XDG_RUNTIME_DIR=desk.dir + "/other", WAYLAND_DISPLAY=desk.dir + "/run/" + desk.env["WAYLAND_DISPLAY"])
    os.makedirs(other["XDG_RUNTIME_DIR"], 0o700)
    second = desk.start("second", [QELEM], other)
    time.sleep(0.2)
    desk.toggle()
    subprocess.run([QELEM, "toggle"], env=other, check=True)
    time.sleep(0.3)
    old_niri = desk.name == "niri" and "26.04" in subprocess.run(["niri", "--version"], capture_output=True, text=True).stdout
    if not old_niri:
        reports = [diagnose(desk).stdout, diagnose(desk, other).stdout]
        assert sum("has the keyboard" in report for report in reports) == 1, "\n".join(reports)
    desk.type("la ")
    desk.wait_for(lambda: desk.read()["text"]["plain"] in ("ላ ", "la "), "the text, but got " + str(desk.read()), 1)
    before = desk.read()["text"]["plain"]
    desk.toggle()
    time.sleep(1.3)
    desk.type("la ")
    if old_niri:
        # A bug of this version: it sends the first one away and forgets the
        # second. Typing still works, and switching again helps.
        desk.expect("plain", before + "la ")
        before += "la "
        subprocess.run([QELEM, "toggle"], env=other, check=True)
        time.sleep(0.1)
        subprocess.run([QELEM, "toggle"], env=other, check=True)
        time.sleep(0.3)
        desk.type("la ")
    desk.expect("plain", before + "ላ ")
    second.terminate()
    second.wait()
    time.sleep(0.2)


def ask(desk, command):
    return subprocess.run([QELEM, command], env=desk.env, check=True, capture_output=True, text=True, timeout=5).stdout.strip()


def diagnose(desk, env=None):
    return subprocess.run([QELEM, "diagnose"], env=env or desk.env, capture_output=True, text=True, timeout=10)


def diagnosing(desk):
    """It finds nothing wrong here, and names what is."""
    healthy = diagnose(desk)
    assert healthy.returncode == 0 and "No problems found" in healthy.stdout, healthy.stdout

    path = desk.dir + "/fcitx5"
    with open(path, "w") as file:
        file.write("#!/bin/sh\nread line\n")
    os.chmod(path, 0o755)
    # KDE runs only the one that is chosen, so there it does no harm.
    rival = subprocess.Popen([path], stdin=subprocess.PIPE)
    time.sleep(0.2)
    crowded = diagnose(desk)
    rival.communicate()
    assert ("fcitx5 is running" in crowded.stdout) == (desk.name != "kwin") == (crowded.returncode == 1), crowded.stdout

    astray = diagnose(desk, desk.env | {"GTK_IM_MODULE": "fcitx"})
    assert astray.returncode == 1 and "GTK_IM_MODULE is set to fcitx" in astray.stdout, astray.stdout

    if desk.name == "x11":
        bare = diagnose(desk, {k: v for k, v in desk.env.items() if k not in ("QT_IM_MODULE", "XMODIFIERS")})
        assert bare.returncode == 1 and "QT_IM_MODULE isn't set" in bare.stdout and "XMODIFIERS=@im=ibus" in bare.stdout, bare.stdout
        desk.ibus_list("set", "['xkb:us::eng']")
        missing = diagnose(desk)
        desk.ibus_list("set", "['xkb:us::eng', 'qelem']")
        assert missing.returncode == 1 and "ibus-setup" in missing.stdout, missing.stdout


def commands(desk):
    for command, state in (("on", "amharic"), ("on", "amharic"), ("off", "english"), ("off", "english"), ("toggle", "amharic")):
        ask(desk, command)
        assert ask(desk, "status") == state, f"{command} should lead to {state}"
    time.sleep(0.15)
    desk.type("la ")
    desk.expect("plain", "ላ ")
    ask(desk, "off")
    second = subprocess.run([QELEM], env=desk.env, capture_output=True, text=True, timeout=5)
    assert second.returncode == 1 and "already running" in second.stderr, second


def sign(desk):
    """It shows up when the language changes, near the bottom, and leaves."""
    if desk.name == "hyprland":
        which = {"HYPRLAND_INSTANCE_SIGNATURE": os.listdir(desk.dir + "/run/hypr")[0]}
        shows = lambda: "qelem" in subprocess.run(["hyprctl", "layers"], env=desk.env | which, capture_output=True, text=True).stdout
    else:
        time.sleep(1.4)
        # The lower half of the middle. A bar can push the sign up.
        middle = int(desk.read()["places"]["area"][0])
        place = (middle - 36, 400, 72, 400)
        before = desk.picture(*place)
        shows = lambda: desk.picture(*place) != before
    time.sleep(1.4)
    assert not shows(), "there is a sign without a reason"
    for name in ("amharic", "english"):
        desk.toggle()
        time.sleep(0.25)
        assert shows(), "no sign for " + name
        folder = os.environ.get("PICTURES")
        if folder and desk.name != "hyprland":
            with open(f"{folder}/{desk.name}-{name}.bgrx", "wb") as file:
                file.write(desk.picture(0, 0, 1280, 800))
        time.sleep(1.2)
        assert not shows(), "the sign stays"


def tray(desk):
    result = subprocess.run([sys.executable, HERE + "/tray.py"], env=desk.env, capture_output=True, text=True, timeout=20)
    assert result.returncode == 0, result.stderr[-600:]
    seen = json.loads(result.stdout)
    for name, on, layout in (("start", False, 0), ("clicked", True, 0), ("chosen", False, 0), ("power-geez", False, 1), ("default", False, 0)):
        icon = seen[name]
        assert icon["ToolTip"][2] == ("Qelem: Amharic" if on else "Qelem: English"), icon
        assert [row[1].get("label") for row in icon["rows"]] == ["Amharic", None, "Qelem (default)", "Qelem (Power Ge'ez)", None, "Quit Qelem"], icon["rows"]
        assert [row[1]["toggle-state"] for row in icon["rows"][2:4]] == [layout == 0, layout == 1], icon["rows"]
        assert icon["rows"][0][1]["toggle-state"] == on, icon["rows"]
        # Four dots lit take more ink than one.
        assert all(right_size for _, _, right_size, _ in icon["IconPixmap"]) and len(icon["IconPixmap"]) == 2, icon["IconPixmap"]
    ink = [seen[name]["IconPixmap"][1][3] for name in ("start", "clicked", "chosen")]
    assert ink[0] == ink[2] and ink[1] > 2 * ink[0], ink


def stops_cleanly(desk):
    """Stopping finishes the letter and gives the keyboard back."""
    desk.toggle()
    desk.type("la s")
    desk.expect("plain", "ላ ", "ስ")
    if desk.qelem:
        desk.qelem.terminate()
        assert desk.qelem.wait(3) == 0, "it didn't stop by itself"
    else:
        ask(desk, "quit")
        time.sleep(0.3)
    desk.type("ok")
    desk.expect("plain", "ላ ስok")
    if desk.qelem:
        desk.revive_qelem()


def old_app(desk):
    """An X11 app without a toolkit. A letter shows up there once it is finished."""
    path = desk.dir + "/xlib.json"

    def read():
        try:
            with open(path) as file:
                return json.load(file)
        except FileNotFoundError:
            return {}

    app = desk.start("xlib", [sys.executable, HERE + "/xlib.py", path], desk.env)
    desk.wait_for(lambda: desk.hands.focus() and read().get("focus"), "the old app")
    desk.type("ok ")
    desk.toggle()
    desk.type("selam nachu l")
    desk.toggle()
    desk.type("ok")
    desk.wait_for(lambda: read()["text"] == "ok ሰላም ናችሁ ልok", "the text, but got " + str(read()), 1.5)
    app.kill()
    app.wait()
    os.remove(path)
    desk.wait_for(desk.hands.focus, "the test window")
    time.sleep(0.3)


def desktop_dies(desk):
    """Qelem ends too, so the next one can start. It once hung on KDE."""
    desk.toggle()
    desk.type("l")
    name = {"kwin": "kwin_wayland", "x11": "ibus-daemon"}.get(desk.name)
    if name:
        subprocess.run(["pkill", "-KILL", "-x", name], check=True)
        gone = lambda: subprocess.run(["pgrep", "-x", "qelem"], capture_output=True).returncode == 1
    else:
        desk.desktop.kill()
        gone = lambda: desk.qelem.poll() is not None
    desk.wait_for(gone, "Qelem to end", 3)
    for log in glob.glob(desk.dir + "/*.log"):
        assert "crashed" not in open(log, errors="replace").read(), "Qelem crashed"


TESTS = [english, words, caps_lock, power_geez, layout_is_kept, switching_finishes_the_letter, backspace, held_backspace, held_letter, filled_field_stays, quick_tabs,
         letter_stays_behind, clicking_away, keys_while_the_focus_moves, password, shortcuts, instant_shortcuts, enter_after_letter, fast_typing, many_switches, killed, second_one_waits,
         diagnosing, commands, sign, tray, old_app, stops_cleanly, desktop_dies]


def main():
    name, *wanted = sys.argv[1:]
    failed = 0
    desk = None
    ran = []
    try:
        desk = Desk(name)
        by_name = {test.__name__: test for test in TESTS}
        for test in [by_name[name] for name in wanted] or TESTS:
            if name in STARTS_QELEM and test is second_one_waits:
                continue
            # There Qelem is a part of IBus, which switches and shows the language.
            if name in USES_IBUS and test in (layout_is_kept, commands, sign, tray, stops_cleanly):
                continue
            # Only these can lose IBus alone, or have apps that use XIM.
            if name == "gnome" and test is desktop_dies or name != "x11" and test is old_app:
                continue
            try:
                if name == "kwin" and test is desktop_dies and stops_cleanly.__name__ in ran:
                    # KDE doesn't start a keyboard again that stopped by itself.
                    desk.close()
                    desk = Desk(name)
                ran.append(test.__name__)
                desk.clear()
                test(desk)
                print("ok    " + test.__name__, flush=True)
            except (AssertionError, TimeoutError) as error:
                failed += 1
                print(f"FAIL  {test.__name__}: {error}", flush=True)
                # Start clean, so one failure doesn't cause the next.
                desk.close()
                desk = Desk(name)
    except TimeoutError as error:
        failed += 1
        print(f"FAIL  {error}")
    finally:
        if os.environ.get("LOGS"):
            for path in glob.glob(tempfile.gettempdir() + "/qelem-*/*.log"):
                print("--", os.path.basename(path), open(path, errors="replace").read()[-2500:])
        if desk:
            desk.close()
    print(f"{name}: {failed} failed", flush=True)
    sys.exit(failed > 0)


main()
