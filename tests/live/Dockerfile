# Every desktop Qelem has to work on, for tests/live/run.py.
ARG BASE=registry.fedoraproject.org/fedora:45
FROM $BASE

RUN dnf -y --setopt=install_weak_deps=False --setopt=keepcache=False install \
        niri sway labwc wayfire cosmic-comp kwin gnome-shell ibus \
        xorg-x11-server-Xvfb libXtst mesa-dri-drivers dbus-daemon \
        gtk4 gtk3 ibus-gtk3 python3-gobject \
    && dnf clean all

# They ask for a higher priority, which a container may not give.
RUN setcap -r /usr/bin/sway; setcap -r /usr/bin/kwin_wayland; true

RUN id tester 2>/dev/null || useradd -m tester
# So that a test can install Qelem for IBus.
RUN mkdir -p /var/cache/ibus && chown -R tester /usr/share/ibus/component /var/cache/ibus
USER tester
ENTRYPOINT []
