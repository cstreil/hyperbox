#!/usr/bin/env bash
# Builds this checkout as the everyday app of this Mac and puts it at /Applications/Hyprpost.app:
# a release build with Qt inside the bundle, so it needs neither this folder nor the Qt install.
# It uses the release profile (~/.hyprpost), apart from `Hyprpost Devel` (~/.hyprpost-devel). It has
# no updater (vpk adds that in build.sh): run this again for a newer version.
#   packaging/macos/install-local.sh            build, check and install
#   packaging/macos/install-local.sh --build    build and check only: dist/local/Hyprpost.app
# The app it replaces goes to the Trash. Quit Hyprpost first.
# Signing: APPLE_SIGN_IDENTITY names a code signing identity of the keychain, else the first "Apple
# Development" one is used. The app then stays the same one to macOS, and the Keychain does not ask
# again after each build. With neither, the signature is ad hoc and it does.
set -euo pipefail
cd "$(dirname "$0")/../.."

qmake=${QMAKE:-$HOME/Qt/6.12.0/macos/bin/qmake}
# The translations are compiled with Qt's lrelease at build time.
for key in QT_HOST_BINS QT_HOST_LIBEXECS; do
  lrelease="$("$qmake" -query "$key")/lrelease"
  [ -x "$lrelease" ] && break
done
[ -x "${lrelease:-}" ] || { echo "Qt at $qmake has no lrelease: install Qt's Linguist tools" >&2; exit 1; }
export QMAKE=$qmake
export MACOSX_DEPLOYMENT_TARGET=${MACOSX_DEPLOYMENT_TARGET:-15.0}
export CARGO_BUILD_RUSTC_WRAPPER=${CARGO_BUILD_RUSTC_WRAPPER:-}
export HYPERBOX_PROFILE=release
# The commit, for `Info.plist` and the About page.
export HYPERBOX_VERSION=${HYPERBOX_VERSION:-0.0.0-$(git rev-parse --short HEAD)}
arch=$(uname -m)
installed=/Applications/Hyprpost.app
old_installed=/Applications/Hyperbox.app
app=dist/local/Hyprpost.app

identity=${APPLE_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -n 's/^ *[0-9]*) \([0-9A-F]*\) "Apple Development: .*/\1/p' | head -n1)}
running() {
  pgrep -f "^($installed|$old_installed)/Contents/MacOS/hyprpost( |\$)" >/dev/null &&
    return 0
  pgrep -f "^$old_installed/Contents/MacOS/hyperbox( |\$)" >/dev/null
}
if [ "${1:-}" != --build ] && running; then
  echo "Hyprpost is running: quit it first" >&2
  exit 1
fi

cargo build --release --locked -p hyperbox --bin hyprpost
mkdir -p dist/local
python3 packaging/macos/bundle.py target/release/hyprpost "$app" --version "$HYPERBOX_VERSION"
# As build.sh: Qt goes into the bundle, without the plugins the app does not use and without the
# other architecture.
"$(dirname "$qmake")/macdeployqt" "$app" -qmldir=crates/app/qml -qmldir=crates/ui/qml
rm -rf "$app/Contents/PlugIns/position" "$app/Contents/PlugIns/canbus" "$app/Contents/PlugIns/sqldrivers"
find "$app" -type f \( -perm -u+x -o -name '*.dylib' \) | while read -r file; do
  if [ "$(lipo -archs "$file" 2>/dev/null | wc -w)" -gt 1 ]; then
    lipo -thin "$arch" "$file" -output "$file.thin" && mv -f "$file.thin" "$file"
  fi
done
codesign --force --deep --sign "${identity:--}" "$app"

# The checks of smoke.sh that need no disk image: the signature, no library from outside, and a
# start of the demo in a folder of its own.
codesign --verify --deep --strict "$app"
outside=$(find "$app" -type f \( -perm -u+x -o -name '*.dylib' \) -exec otool -L {} + 2>/dev/null |
  grep -E '^\s+(/opt/homebrew|/usr/local|/Users)' | sort -u || true)
if [ -n "$outside" ]; then echo "libraries outside the bundle:"; echo "$outside"; exit 1; fi
work=$(mktemp -d)
HYPERBOX_HOME="$work/home" TMPDIR="$work" "$app/Contents/MacOS/hyprpost" --demo >"$work/log" 2>&1 &
pid=$!
sleep 8
if ! kill -0 "$pid" 2>/dev/null; then
  echo "the app ended early:"
  tail -n 40 "$work/log"
  exit 1
fi
kill "$pid"
wait "$pid" 2>/dev/null || true
rm -rf "$work"
echo "built and checked $app ($HYPERBOX_VERSION)"
[ "${1:-}" != --build ] || exit 0

if running; then
  echo "Hyprpost is running: quit it and run this again" >&2
  exit 1
fi
if [ -e "$installed" ]; then
  mv "$installed" "$HOME/.Trash/Hyprpost $(date +%Y-%m-%d-%H%M%S).app"
fi
if [ -e "$old_installed" ]; then
  mv "$old_installed" "$HOME/.Trash/Hyperbox $(date +%Y-%m-%d-%H%M%S).app"
fi
ditto "$app" "$installed"
# One copy only, or Spotlight and Launch Services find two apps with one bundle ID.
rm -rf "$app"
echo "installed $installed"
