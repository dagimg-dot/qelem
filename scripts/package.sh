#!/bin/sh
# Builds the archive of a release, for the processor this runs on:
#
#   scripts/package.sh        makes dist/qelem-VERSION-linux-ARCH.tar.gz
#                             and the same name with .debug.gz
#
# The second has the debug information, six times the size of the program. Only
# reading a crash needs it: addr2line -e FILE.debug ADDRESS names the line.
#
# A plain `zig build` is for this computer only: it uses all that its processor
# can do, and needs a glibc as new as the one here.
set -eu
cd "$(dirname "$0")/.."

glibc=2.31
arch=$(uname -m)
version=$(sed -n 's/^    \.version = "\(.*\)",$/\1/p' build.zig.zon)
grep -q "<version>$version</version>" packaging/qelem.xml || {
	echo "error: packaging/qelem.xml has another version than build.zig.zon ($version)" >&2
	exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# For a fixed glibc Zig looks at nothing on this computer, so hand it what it
# needs, and no more: the other headers here belong to another glibc.
mkdir -p "$work/system/lib" "$work/system/include"
for lib in wayland-client xkbcommon; do
	ln -s "$(pkg-config --variable=libdir "$lib")/lib$lib.so" "$work/system/lib/"
done
ln -s "$(pkg-config --variable=includedir wayland-client)/wayland-util.h" "$work/system/include/"

name="qelem-$version-linux-$arch"
zig build --release=safe -Dtarget="$arch-linux-gnu.$glibc" -Dcpu=baseline --search-prefix "$work/system" --prefix "$work/$name"
cp LICENSE README.md "$work/$name/"
mkdir -p dist

exe="$work/$name/bin/qelem"
objcopy --only-keep-debug "$exe" "$work/$name.debug"
objcopy --strip-all --add-gnu-debuglink="$work/$name.debug" "$exe"
gzip -9nc "$work/$name.debug" >"dist/$name.debug.gz"

tar -czf "dist/$name.tar.gz" --owner=0 --group=0 -C "$work" "$name"
echo "dist/$name.tar.gz"
echo "dist/$name.debug.gz"
