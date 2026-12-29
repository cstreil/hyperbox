#!/usr/bin/env bash
# A smoke check of the AppImage on a clean Ubuntu 24.04 with a desktop's base libraries (the ones
# the AppImage leaves to the system: GL, X11, fontconfig, Wayland, ALSA). Every library resolves,
# and the binary starts. Run it as root in ubuntu:24.04:
#   docker run --rm -v "$PWD/dist:/dist:ro" -v "$PWD/packaging:/p:ro" ubuntu:24.04 /p/appimage/smoke.sh /dist/appimage/Hyprpost-2026.12.0-linux-x86_64.AppImage
set -euo pipefail
appimage=$1
apt-get update -qq
# libsm6 and libice6: Qt's X11 platform needs them on aarch64, and linuxdeploy leaves them to the
# system. A Wayland session does not load them.
apt-get install -y -qq --no-install-recommends libgl1 libegl1 libx11-6 libx11-xcb1 libxcb1 libsm6 libice6 \
  libfontconfig1 libfreetype6 libasound2t64 libexpat1 libgbm1 libwayland-client0 libxcb-dri3-0 binutils \
  libgl1-mesa-dri xvfb xauth dbus >/dev/null
cd "$(mktemp -d)"
"$appimage" --appimage-extract >/dev/null
missing=$(find squashfs-root \( -name '*.so*' -o -path '*/usr/bin/hyprpost' \) -type f \
  -exec ldd {} + 2>/dev/null | grep 'not found' | sort -u || true)
if [ -n "$missing" ]; then echo "missing libraries:"; echo "$missing"; exit 1; fi
echo "libraries: all found"
# The Velopack install context: without it the AppImage never updates (docs/adr/0017).
for f in UpdateNix sq.version; do
  [ -f "squashfs-root/usr/bin/$f" ] || { echo "missing usr/bin/$f: not packed by vpk"; exit 1; }
done
echo "updater: present"
# What AppImage managers and AppImageUpdate read (docs/release.md).
arch=$(uname -m)
version=$(basename "$appimage" "-linux-$arch.AppImage")
version=${version#Hyprpost-}
release=latest
[[ $version != *-nightly.* ]] || release=nightly
info=$(readelf --string-dump=.upd_info "$appimage")
[[ $info == *"gh-releases-zsync|cstreil|hyprpost|$release|Hyprpost-*-linux-$arch.AppImage.zsync"* ]] \
  || { echo "no update information in the AppImage's runtime"; exit 1; }
grep -qx "X-AppImage-Version=$version" squashfs-root/*.desktop \
  || { echo "the desktop file does not name version $version"; exit 1; }
echo "update information: present"
# The demo runs for 15 s on a virtual X11 screen, in a home folder of its own; `timeout` ends it
# (124). Any other exit is a crash or a failed start.
mkdir -m 700 run
code=0
HYPERBOX_HOME="$PWD/home" XDG_RUNTIME_DIR="$PWD/run" xvfb-run -a -s "-screen 0 1280x800x24" \
  dbus-run-session -- timeout 15 squashfs-root/AppRun --demo >start.log 2>&1 || code=$?
[ "$code" = 124 ] || { echo "the app ended early (exit $code):"; tail -n 40 start.log; exit 1; }
echo "start: runs"
