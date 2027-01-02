<p align="center">
  <img src="assets/qelem.svg" width="112" alt="">
</p>

<h1 align="center">Qelem · ቀለም</h1>

<p align="center">
  An Amharic keyboard for Linux.<br>
  Type <code>selam</code> and get ሰላም, in the apps you already use.
</p>

<p align="center">
  <a href="https://github.com/dagimg-dot/qelem/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/dagimg-dot/qelem?style=flat-square&color=D43A1E&label=release"></a>
  <a href="https://github.com/dagimg-dot/qelem/releases"><img alt="GitHub downloads" src="https://img.shields.io/github/downloads/dagimg-dot/qelem/total?style=flat-square&logo=github&label=downloads&color=D43A1E"></a>
  <a href="https://github.com/dagimg-dot/qelem/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/dagimg-dot/qelem/ci.yml?event=push&style=flat-square&label=ci"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-555?style=flat-square"></a>
</p>

<p align="center">
  <a href="https://tryqelem.netlify.app"><strong>Website</strong></a> ·
  <a href="https://tryqelem.netlify.app/type-amharic-online/">Type online</a> ·
  <a href="https://tryqelem.netlify.app/type-amharic-on-linux/">Guide</a> ·
  <a href="#typing">Typing</a> ·
  <a href="#install">Install</a> ·
  <a href="#set-it-up">Set it up</a> ·
  <a href="#commands">Commands</a> ·
  <a href="#development">Development</a>
</p>

Qelem works on niri, Sway, labwc, Wayfire, Hyprland, COSMIC, KDE Plasma and GNOME, and on X11. It is one small program that talks to the desktop itself, so it doesn't need fcitx5. GNOME and X11 only let keyboards in through IBus, which GNOME already runs.

It is new and in its first days of daily use.

## Typing

Type the sound of a letter: a consonant, then its vowel.

| Keys | Letter | | Keys | Letter |
|---|---|---|---|---|
| `le` | ለ | | `lE` or `lee` | ሌ |
| `lu` | ሉ | | `l` | ል |
| `li` | ሊ | | `lo` | ሎ |
| `la` | ላ | | `lua` | ሏ |

Capital letters are different sounds:

| Keys | Letter | | Keys | Letter |
|---|---|---|---|---|
| `t` `T` | ት ጥ | | `n` `N` | ን ኝ |
| `c` `C` | ች ጭ | | `s` `S` | ስ ጽ |
| `p` `P` | ፕ ጵ | | `h` `H` | ህ ሕ |
| `z` `Z` | ዝ ዥ | | `x` | ሽ |

A few more that help:

| Keys | Result | |
|---|---|---|
| `ssra` | ሥራ | Doubled letters give the other letter with the same sound |
| `mel'ak` | መልአክ | `'` keeps two letters apart |
| `new.` | ነው። | A dot ends the sentence, and stays a dot in `3.5` |
| `` `2018 `` | ፳፻፲፰ | Ge'ez numbers |

### Power Ge'ez

If your fingers know Power Ge'ez from Windows, Qelem can type that way too. Choose **Qelem (Power Ge'ez)** in the tray menu, or run `qelem layout power-geez`. On GNOME and X11, add it as an input source.

| Keys | Result | |
|---|---|---|
| `slame` | ሰላም | A consonant alone is the 1st form, and `e` gives the 6th |
| `mlexke` | መልአክ | `x` is አ, and vowels go on it |
| `h` `H` `s` `t` `T` with Caps Lock | ኀ ኸ ሸ ጸ ፀ | A second set of letters |
| `lwa` `shwa` `tswa` with Caps Lock | ሏ ሿ ጿ | |
| `::` `,` `;` `-` `.` | ። ፣ ፤ ፦ ፥ | They stay plain in `3.5`, `1,000`, `3:30` and `2026-01-02` |
| `1` `2` … `9` `0` with Caps Lock | ፻ ፳ … ፺ ፼ | `` `2018 `` works here too |

### In both

There is no timer: a letter waits for its vowel as long as you do. Password fields get plain English. On Wayland, old X11 apps do too.

## Install

```sh
curl -fsSL https://tryqelem.netlify.app/install.sh | sh
```

It works on any distribution with glibc, on x86_64 and arm64. Run it again to update. To remove Qelem:

```sh
curl -fsSL https://tryqelem.netlify.app/install.sh | sh -s -- --uninstall
```

## Set it up

**niri, Sway, labwc, Wayfire, Hyprland and COSMIC**

The installer starts Qelem, now and at every login. Bind a key to `qelem toggle`. On niri:

```kdl
Mod+Space repeat=false { spawn "qelem" "toggle"; }
```

Wayfire also needs `enable_input_method_v2 = true` under `[workarounds]`.

**KDE Plasma**

Choose Qelem in System Settings › Virtual Keyboard, and bind a key to `qelem toggle`.

**GNOME**

Log out and in. Add **Qelem (default)** in Settings › Keyboard › Input Sources, and switch with `Super+Space`.

**X11** (Xfce, MATE, i3 and others)

Install the `ibus` package before Qelem. Put these lines in `~/.xprofile`, then log out and in:

```sh
export GTK_IM_MODULE=ibus QT_IM_MODULE=ibus XMODIFIERS=@im=ibus
ibus-daemon --daemonize --xim --replace
```

Run `ibus-setup` (a package of its own on Fedora), add **Qelem (default)** under Input Method › Add › Amharic, and switch with `Super+Space`.

## Commands

| Command | |
|---|---|
| `qelem toggle` | Switches between Amharic and English |
| `qelem on`, `qelem off` | Switches to Amharic, or to English |
| `qelem status` | Prints `amharic` or `english` |
| `qelem layout` | Shows the layouts, and which one you type with |
| `qelem layout power-geez` | Switches to that layout, and keeps it. `default` goes back |
| `qelem quit` | Stops the keyboard |
| `qelem diagnose` | Finds out why Amharic doesn't work, and says how to fix it |
| `qelem version` | Prints the version |
| `qelem type` | Turns the keys on standard input into Amharic. With `power-geez` after it, `\|` stands for Caps Lock |

The tray icon shows four dots (።) in Amharic and one in English. Click it to switch, or open its menu to change the layout. On GNOME and X11, IBus shows the language and `Super+Space` takes the place of these commands.

## Development

You need [Zig](https://ziglang.org/download/) 0.17, `wayland-scanner`, and the development files of `wayland-client` and `xkbcommon`.

```sh
zig build           # makes zig-out/bin/qelem
zig build test      # unit tests
tests/live/all.sh   # types into every desktop, each in its own container
```

To install your own build, run `zig build --release=safe` and `sudo cp -r zig-out/* /usr/`.

To make a release, set the version in `build.zig.zon` and `packaging/qelem.xml`, then push a tag such as `v0.1.0`. Each release has the debug information in files of their own: `addr2line -e qelem-VERSION-linux-ARCH.debug ADDRESS` turns an address from a crash into a line of code.

## License

[MIT](LICENSE). The files in `protocols/` carry their own licenses.
