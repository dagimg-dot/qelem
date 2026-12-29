#!/bin/sh
# Installs the archive in dist/ on another distribution, tries it and removes it:
#
#   scripts/package.sh && tests/install.sh debian:12 fedora:latest
set -eu
cd "$(dirname "$0")/.."
(cd dist && sha256sum qelem-*.tar.gz >SHA256SUMS)

for image in "$@"; do
	echo "== $image"
	docker run --rm --user 0 --entrypoint sh -v "$PWD/dist:/dist:ro" -v "$PWD/scripts:/scripts:ro" "$image" -euc '
		if command -v apt-get; then apt-get update && apt-get install -y curl libwayland-client0 libxkbcommon0
		elif command -v dnf; then dnf -y install libwayland-client libxkbcommon
		elif command -v pacman; then pacman -Syu --noconfirm wayland libxkbcommon
		elif command -v zypper; then zypper -n install curl tar gzip findutils libwayland-client0 libxkbcommon0
		fi >/tmp/log 2>&1 || { cat /tmp/log; exit 1; }

		files() { find /usr/local /usr/share/ibus ! -type d | sort; }
		mkdir -p /usr/share/ibus/component
		before=$(files)
		export QELEM_SOURCE=file:///dist
		# Twice, because the second time is an update.
		sh /scripts/install.sh
		sh /scripts/install.sh 2>/dev/null
		test "qelem $(ls /dist | sed -n "s/^qelem-\(.*\)-linux-$(uname -m)\.tar\.gz$/\1/p")" = "$(qelem version)"
		test "$(echo "selam new." | qelem type)" = "ሰላም ነው።"
		grep -q "^ExecStart=/usr/local/bin/qelem$" /usr/local/lib/systemd/user/qelem.service
		grep -q "<exec>/usr/local/bin/qelem ibus</exec>" /usr/share/ibus/component/qelem.xml
		grep -q "^Exec=/usr/local/bin/qelem$" /usr/local/share/applications/qelem.desktop

		sh /scripts/install.sh --uninstall
		test "$(files)" = "$before" || { echo "it left something behind"; exit 1; }
	'
	echo "ok    $image"
done
