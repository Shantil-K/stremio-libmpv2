#!/bin/bash
# DEV CHANNEL: compile Stremio's newer Linux app (GTK 4, WebKitGTK, libmpv2) and
# package it as stremio-dev. It can be installed next to the normal package.
#
# Run it as root inside a clean Ubuntu 26.04 container, as the GitHub workflow does:
#   docker run --rm -v "$PWD:/w" -w /w ubuntu:26.04 ./build.sh out
#
# Usage: build.sh [output folder]     STREMIO_REF=<branch, tag or commit> to pick a source
set -euo pipefail

OUT=$(realpath -m "${1:-out}")
REF=${STREMIO_REF:-main}
REPO=https://github.com/Stremio/stremio-linux-shell.git
REVISION=1
APP=com.stremio.Stremio
export DEBIAN_FRONTEND=noninteractive

[ "$(id -u)" = 0 ] || { echo "Run this as root in a container, not on your own system." >&2; exit 1; }
. /etc/os-release

echo "==> Installing build tools"
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
    ca-certificates git wget build-essential pkg-config dpkg-dev cargo rustc gettext libglib2.0-dev-bin \
    libgtk-4-dev libadwaita-1-dev libwebkitgtk-6.0-dev libmpv-dev libepoxy-dev libssl-dev >/dev/null

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
SRC=$WORK/src ROOT=$WORK/root LIB=/usr/lib/stremio-dev

echo "==> Getting the source ($REF)"
git init -q "$SRC"
cd "$SRC"
git remote add origin "$REPO"
git fetch -q --depth 1 origin "$REF"
git checkout -q FETCH_HEAD
COMMIT=$(git rev-parse --short HEAD)
VERSION=$(sed -nE '/^\[package\]/,/^\[/s/^version = "([^"]+)".*/\1/p' Cargo.toml)
SERVER_VERSION=$(sed -nE '/^\[package\.metadata\.server\]/,/^\[dep/s/^version = "v([^"]+)".*/\1/p' Cargo.toml)
[[ $VERSION =~ ^[0-9.]+$ && $SERVER_VERSION =~ ^[0-9.]+$ ]] ||
    { echo "Can't read upstream's versions: '$VERSION' '$SERVER_VERSION'" >&2; exit 1; }
SERVER_URL=https://dl.strem.io/server/v$SERVER_VERSION/desktop/server.js

echo "==> Compiling Stremio $VERSION ($COMMIT) with $(rustc --version)"
export CARGO_HOME=$WORK/cargo STREMIO_LOCALEDIR=/usr/share/locale
cargo build --release --locked --features offline-build
BIN=target/release/stremio-linux-shell
readelf -d $BIN | grep -q 'NEEDED.*libmpv\.so\.2' || { echo "Not linked to libmpv.so.2" >&2; exit 1; }

echo "==> Checksum of Stremio's streaming server $SERVER_VERSION"
wget -qO "$WORK/server.js" "$SERVER_URL"
[ -s "$WORK/server.js" ] || { echo "Empty server.js" >&2; exit 1; }
SERVER_SHA=$(sha256sum < "$WORK/server.js" | cut -d' ' -f1)

echo "==> Packaging"
install -Dm755 -s $BIN "$ROOT$LIB/stremio"
mkdir -p "$ROOT/usr/bin"
cat > "$ROOT/usr/bin/stremio-dev" <<EOF
#!/bin/sh
# These match upstream's own launcher settings.
export GSK_RENDERER="\${GSK_RENDERER:-opengl}" ANV_DEBUG="\${ANV_DEBUG:-video-decode,video-encode}"
export SERVER_PATH=$LIB/server.js
exec $LIB/stremio "\$@"
EOF
chmod 755 "$ROOT/usr/bin/stremio-dev"
SHARE=$ROOT/usr/share
install -Dm644 data/$APP.gschema.xml -t "$SHARE/glib-2.0/schemas"
install -Dm644 data/icons/$APP.svg -t "$SHARE/icons/hicolor/scalable/apps"
install -Dm644 LICENSE "$SHARE/doc/stremio-dev/copyright"
install -d "$SHARE/applications" "$SHARE/dbus-1/services"
sed -E 's/^Name=.*/Name=Stremio (Dev)/; s/^Exec=stremio/Exec=stremio-dev/' data/$APP.desktop > "$SHARE/applications/$APP.desktop"
sed -E 's#^Exec=[^ ]+#Exec=/usr/bin/stremio-dev#' data/$APP.service > "$SHARE/dbus-1/services/$APP.service"
grep -q '^Exec=stremio-dev' "$SHARE/applications/$APP.desktop"
for po in po/*.po; do
    lang=$(basename "$po" .po)
    install -d "$SHARE/locale/$lang/LC_MESSAGES"
    msgfmt -o "$SHARE/locale/$lang/LC_MESSAGES/stremio.mo" "$po"
done

# server.js is Stremio's own closed-source file, so it isn't put in the package.
# It is downloaded from Stremio during installation and checked.
cat > "$ROOT$LIB/get-server" <<EOF
#!/bin/sh
# Download Stremio's streaming server and check that it is the expected file.
set -e
url='$SERVER_URL'
sha='$SERVER_SHA'
file=$LIB/server.js
if [ -f "\$file" ] && echo "\$sha  \$file" | sha256sum -c --status; then exit 0; fi
tmp=\$(mktemp $LIB/.server.XXXXXX)
trap 'rm -f "\$tmp"' EXIT
wget -q --tries=3 --timeout=30 -O "\$tmp" "\$url"
echo "\$sha  \$tmp" | sha256sum -c --status || { echo "The downloaded server.js isn't the expected file." >&2; exit 1; }
chmod 644 "\$tmp"
mv "\$tmp" "\$file"
EOF
chmod 755 "$ROOT$LIB/get-server"

mkdir -p "$WORK/shlibs/debian" "$ROOT/DEBIAN"
printf 'Source: stremio-dev\n\nPackage: stremio-dev\nArchitecture: any\n' > "$WORK/shlibs/debian/control"
LIBS=$(cd "$WORK/shlibs" && dpkg-shlibdeps -O "$ROOT$LIB/stremio" 2>/dev/null | sed -n 's/^shlibs:Depends=//p')
cat > "$ROOT/DEBIAN/control" <<EOF
Package: stremio-dev
Version: $VERSION+server$SERVER_VERSION-$REVISION~ubuntu$VERSION_ID
Architecture: $(dpkg --print-architecture)
Maintainer: Shantil-K <Shantil-K@users.noreply.github.com>
Installed-Size: $(du -sk "$ROOT" | cut -f1)
Depends: nodejs, wget, ca-certificates, libepoxy0, $LIBS
Suggests: ffmpeg
Section: video
Priority: optional
Homepage: https://www.stremio.com
Description: The next generation media center (dev channel)
 Unofficial build of Stremio's newer Linux app, which uses GTK 4 and WebKitGTK
 instead of Qt 5. It can be installed next to the stremio package.
 Source: https://github.com/Stremio/stremio-linux-shell at commit $COMMIT.
EOF
cat > "$ROOT/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e
if [ "\$1" = configure ] && ! $LIB/get-server; then
    echo "Stremio is installed, but its streaming server couldn't be downloaded." >&2
    echo "Once you're online, run: sudo $LIB/get-server" >&2
fi
EOF
cat > "$ROOT/DEBIAN/postrm" <<EOF
#!/bin/sh
set -e
case "\$1" in remove|purge) rm -f $LIB/server.js; rmdir $LIB 2>/dev/null || true ;; esac
EOF
chmod 755 "$ROOT"/DEBIAN/post*

DEPENDS=$(sed -n 's/^Depends: //p' "$ROOT/DEBIAN/control")
if grep -qE 'libmpv1|libqt5' <<<"$DEPENDS" || ! grep -q 'libmpv2' <<<"$DEPENDS" || ! grep -q 'libwebkitgtk-6' <<<"$DEPENDS"; then
    echo "Unexpected dependencies: $DEPENDS" >&2; exit 1
fi

mkdir -p "$OUT"
DEB=$OUT/stremio-dev_$VERSION-server$SERVER_VERSION-${REVISION}_ubuntu${VERSION_ID}_$(dpkg --print-architecture).deb
dpkg-deb --root-owner-group -Zxz -b "$ROOT" "$DEB" >/dev/null
echo "==> Built $DEB"
dpkg-deb -f "$DEB" Version Depends
