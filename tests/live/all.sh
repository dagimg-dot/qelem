#!/bin/sh
# Runs the live tests on every desktop, each in its own container, two at a time.
#
#     docker build -t qelem-desktops tests/live
#     docker build -t qelem-hyprland -f tests/live/Dockerfile.hyprland tests/live
#     zig build && tests/live/all.sh [DESKTOP...]
cd "$(dirname "$0")/../.." || exit 1
[ $# -gt 0 ] || set -- niri sway labwc wayfire cosmic hyprland kwin gnome x11

logs=$(mktemp -d)
printf '%s\n' "$@" | xargs -P 2 -I NAME sh -c '
    image=qelem-desktops more=
    case NAME in
        hyprland) image=qelem-hyprland more="--device /dev/dri/renderD128" ;;
        kwin) more="--device /dev/dri/renderD128" ;;
    esac
    docker run --rm --init --network none --memory 2g --shm-size 256m $more -e LOGS -v "$PWD:/qelem:ro" $image \
        timeout 200 python3 /qelem/tests/live/run.py NAME > "$0/NAME" 2>&1
    echo "== NAME"; cat "$0/NAME"' "$logs"
grep -L ": 0 failed" "$logs"/* | sed 's|.*/|not passing: |'
