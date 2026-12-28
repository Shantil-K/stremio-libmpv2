#!/bin/bash
# Install a built stremio-dev .deb in a clean Ubuntu container and check that it starts.
# Usage: test.sh <package.deb>
set -euo pipefail
DEB=$(realpath "$1")
LIB=/usr/lib/stremio-dev
export DEBIAN_FRONTEND=noninteractive
[ "$(id -u)" = 0 ] || { echo "Run this as root in a container, not on your own system." >&2; exit 1; }

echo "==> Installing"
apt-get update -qq
apt-get install -y -qq --no-install-recommends "$DEB" xvfb xauth dbus curl procps imagemagick x11-apps libgl1-mesa-dri libegl-mesa0 >/dev/null

echo "==> Checking files and libraries"
if dpkg-query -W -f '${Package} ${Status}\n' 'libqt5*' libmpv1 2>/dev/null | grep 'install ok'; then echo "Qt 5 or libmpv1 got installed" >&2; exit 1; fi
if ldd $LIB/stremio | grep 'not found'; then exit 1; fi
ldd $LIB/stremio | grep 'libmpv\.so\.2'
[ -s $LIB/server.js ] || { echo "server.js is missing" >&2; exit 1; }
[ -s /usr/share/glib-2.0/schemas/gschemas.compiled ] || { echo "settings schema isn't compiled" >&2; exit 1; }

echo "==> Starting Stremio on a virtual screen"
# WebKit's own sandbox can't be nested in a container, so it is off for this test only.
LOG=$(mktemp) HOME=$(mktemp -d)
export HOME WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1 LIBGL_ALWAYS_SOFTWARE=1 GDK_BACKEND=x11 DISPLAY=:77 NO_AT_BRIDGE=1
Xvfb :77 -screen 0 1280x720x24 >/dev/null 2>&1 &
sleep 2
dbus-run-session -- stremio-dev >"$LOG" 2>&1 &
APP=$!
ok=
for _ in $(seq 45); do
    kill -0 $APP 2>/dev/null || break
    if curl -fsS -m 2 http://127.0.0.1:11470/settings >/dev/null 2>&1; then ok=1; break; fi
    sleep 1
done
colours=0
if [ -n "$ok" ]; then
    # Wait until the interface is drawn: a blank window has only a few colours.
    for _ in $(seq 40); do
        kill -0 $APP 2>/dev/null || { ok=; break; }
        colours=$(xwd -root -silent 2>/dev/null | convert xwd:- -format %k info: 2>/dev/null || echo 0)
        [ "$colours" -gt 200 ] && break
        sleep 1
    done
fi
if [ -n "$ok" ]; then  # let it finish loading, and make sure it stays open
    sleep 15
    kill -0 $APP 2>/dev/null || ok=
    colours=$(xwd -root -silent | convert xwd:- -format %k info:)
fi
echo "Colours on screen: $colours"
[ -n "${SHOT:-}" ] && { xwd -root -silent | convert xwd:- "$SHOT" || true; }
if grep -E 'panicked|cannot open shared object' "$LOG"; then ok=; fi
[ "$colours" -gt 200 ] || ok=
pkill -f $LIB/stremio 2>/dev/null || true
[ -n "$ok" ] || { echo "Stremio didn't start properly:" >&2; tail -40 "$LOG" >&2; exit 1; }
echo "==> Stremio started, drew its interface and its streaming server answered"
