#!/bin/sh
# Installs Qelem from a GitHub release on Linux (x86_64, arm64), or updates it.
#
#   curl -fsSL https://tryqelem.netlify.app/install.sh | sh
#
# To remove it again:
#
#   curl -fsSL https://tryqelem.netlify.app/install.sh | sh -s -- --uninstall
#
# QELEM_VERSION picks a release such as 0.1.0 (default: the latest).
# QELEM_SOURCE picks another place to download from. The tests use it.
set -eu

repo=dagimg-dot/qelem
prefix=/usr/local
# The only place where IBus looks.
ibus=/usr/share/ibus/component

say() { printf '%s\n' "$*" >&2; }
die() {
	say "error: $*"
	exit 1
}

as_root() {
	if [ "$(id -u)" = 0 ]; then
		"$@"
	elif command -v sudo >/dev/null 2>&1; then
		sudo "$@"
	elif command -v doas >/dev/null 2>&1; then
		doas "$@"
	else
		die "this needs sudo or doas, or run it as root"
	fi
}

fetch() {
	if command -v curl >/dev/null 2>&1; then
		curl -fsSL --retry 3 -o "$2" "$1" || die "could not download $1"
	elif command -v wget >/dev/null 2>&1; then
		wget -q -O "$2" "$1" || die "could not download $1"
	else
		die "curl or wget is required"
	fi
}

# Whether this user has services that can be started from here.
has_user_services() {
	[ "$(id -u)" != 0 ] && command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1
}

uninstall() {
	if has_user_services; then systemctl --user disable --now qelem.service >/dev/null 2>&1 || true; fi
	as_root rm -f "$prefix/bin/qelem" \
		"$prefix/lib/systemd/user/qelem.service" \
		"$prefix/share/applications/qelem.desktop" \
		"$prefix/share/icons/hicolor/scalable/apps/qelem.svg" \
		"$prefix/share/icons/hicolor/symbolic/apps/qelem-amharic-symbolic.svg" \
		"$prefix/share/icons/hicolor/symbolic/apps/qelem-english-symbolic.svg"
	if [ -e "$ibus/qelem.xml" ]; then as_root rm -f "$ibus/qelem.xml"; fi
	say "Removed Qelem. If a key is bound to \`qelem toggle\`, you can remove that too."
}

download() {
	case "$(uname -s)" in
	Linux) ;;
	*) die "Qelem is for Linux only" ;;
	esac
	case "$(uname -m)" in
	x86_64 | amd64) arch=x86_64 ;;
	aarch64 | arm64) arch=aarch64 ;;
	*) die "no build for $(uname -m). To build it yourself, see https://github.com/$repo" ;;
	esac

	# The archive names in SHA256SUMS carry the version, so the latest one is
	# found without GitHub's API and its rate limit.
	version=${QELEM_VERSION:-}
	if [ -n "${QELEM_SOURCE:-}" ]; then
		base=$QELEM_SOURCE
	elif [ -n "$version" ]; then
		base="https://github.com/$repo/releases/download/v${version#v}"
	else
		base="https://github.com/$repo/releases/latest/download"
	fi
	fetch "$base/SHA256SUMS" "$tmp/SHA256SUMS"
	line=$(grep -E "  qelem-[^ ]+-linux-$arch\.tar\.gz\$" "$tmp/SHA256SUMS" | head -n 1)
	[ -n "$line" ] || die "the release has no archive for $arch"
	archive=${line##* }
	version=${archive#qelem-}
	version=${version%-linux-"$arch".tar.gz}

	say "Downloading Qelem $version for $arch"
	fetch "$base/$archive" "$tmp/$archive"
	(cd "$tmp" && printf '%s\n' "$line" | sha256sum -c - >/dev/null) || die "checksum mismatch for $archive"
	tar -xzf "$tmp/$archive" -C "$tmp"
	files="$tmp/${archive%.tar.gz}"

	if [ "$(echo selam | "$files/bin/qelem" type 2>"$tmp/why")" != ሰላም ]; then
		cat "$tmp/why" >&2
		die "the ready-made program doesn't run here. It needs glibc, libwayland-client and libxkbcommon. To build it yourself, see https://github.com/$repo"
	fi
}

place() {
	# The files name /usr/bin, where a package would put the program.
	sed "s|/usr/bin/qelem|$prefix/bin/qelem|" "$files/lib/systemd/user/qelem.service" >"$tmp/qelem.service"
	sed "s|/usr/bin/qelem|$prefix/bin/qelem|" "$files/share/ibus/component/qelem.xml" >"$tmp/qelem.xml"
	sed "s|^Exec=qelem|Exec=$prefix/bin/qelem|" "$files/share/applications/qelem.desktop" >"$tmp/qelem.desktop"
	icons="$prefix/share/icons/hicolor"

	[ "$(id -u)" = 0 ] || say "Installing to $prefix. This may ask for your password."
	as_root mkdir -p "$prefix/bin" "$prefix/lib/systemd/user" "$prefix/share/applications" "$icons/scalable/apps" "$icons/symbolic/apps"
	# Moved into place, because the old one may be running.
	as_root install -m 755 "$files/bin/qelem" "$prefix/bin/.qelem.new"
	as_root mv -f "$prefix/bin/.qelem.new" "$prefix/bin/qelem"
	as_root install -m 644 "$tmp/qelem.service" "$prefix/lib/systemd/user/"
	as_root install -m 644 "$tmp/qelem.desktop" "$prefix/share/applications/"
	as_root install -m 644 "$files/share/icons/hicolor/scalable/apps/qelem.svg" "$icons/scalable/apps/"
	as_root install -m 644 "$files/share/icons/hicolor/symbolic/apps/"*.svg "$icons/symbolic/apps/"
	if [ -d "$ibus" ]; then
		as_root install -m 644 "$tmp/qelem.xml" "$ibus/" || say "This system keeps /usr read-only, so GNOME and IBus won't find Qelem. Other desktops will."
	fi
	say "Installed Qelem $version."
}

# There IBus brings the keys, and nothing but the user's login starts it.
x11_steps() {
	if [ ! -e "$ibus/qelem.xml" ]; then
		say "On X11 Qelem needs IBus. Install the ibus package, then run this again."
		return
	fi
	say "On X11 Qelem works through IBus. Put these lines in ~/.xprofile, then log out and in:"
	say ""
	say "  export GTK_IM_MODULE=ibus QT_IM_MODULE=ibus XMODIFIERS=@im=ibus"
	say "  ibus-daemon --daemonize --xim --replace"
	say ""
	say "Then run ibus-setup, add Qelem under Input Method > Add > Amharic, and switch with Super+Space."
}

next_steps() {
	say ""
	case "${XDG_CURRENT_DESKTOP:-}" in
	*GNOME*)
		say "Log out and in. Then add Qelem in Settings > Keyboard > Input Sources, and switch with Super+Space."
		return
		;;
	esac
	# sudo keeps DISPLAY but not WAYLAND_DISPLAY, so root can't tell.
	if [ "$(id -u)" != 0 ] && [ -z "${WAYLAND_DISPLAY:-}" ] && [ -n "${DISPLAY:-}" ]; then
		x11_steps
		return
	fi
	case "${XDG_CURRENT_DESKTOP:-}" in
	*KDE*)
		say "Choose Qelem in System Settings > Virtual Keyboard, and bind a key to: qelem toggle"
		return
		;;
	esac

	if has_user_services && [ -n "${WAYLAND_DISPLAY:-}" ]; then
		systemctl --user daemon-reload
		systemctl --user --quiet enable qelem.service
		systemctl --user restart qelem.service
		say "Qelem is running, and starts at every login. Bind a key to: qelem toggle"
	else
		say "Start \`qelem\` with your desktop, for example: systemctl --user enable --now qelem"
		say "Then bind a key to: qelem toggle"
	fi
	case "${XDG_CURRENT_DESKTOP:-}" in
	*[Ww]ayfire*) say "Wayfire also needs enable_input_method_v2 = true under [workarounds]." ;;
	esac
	for other in fcitx5 ibus-daemon; do
		if pgrep -x "$other" >/dev/null 2>&1; then
			say "$other is running too. A desktop takes one keyboard program at a time, so stop that one."
		fi
	done
	if [ -n "${GTK_IM_MODULE:-}${QT_IM_MODULE:-}" ]; then
		say "GTK_IM_MODULE or QT_IM_MODULE is set. Remove them, or those apps won't hear from Qelem."
	fi
}

# In a function, so that a download that stops halfway runs nothing.
main() {
	case "${1:-}" in
	--uninstall)
		uninstall
		return
		;;
	"") ;;
	*) die "unknown option $1. The only one is --uninstall" ;;
	esac

	if [ -e /usr/bin/qelem ]; then
		die "a package has already installed Qelem in /usr/bin. Update it the same way, or remove it first"
	fi

	tmp=$(mktemp -d)
	trap 'rm -rf "$tmp"' EXIT
	trap 'exit 1' INT TERM
	download
	place
	next_steps
	say "If something doesn't work, run: qelem diagnose"
}

main "$@"
