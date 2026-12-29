#!/bin/sh
# Tests the ownership checks of packaging/install.sh without touching the real home or running an
# AppImage. The Linux installer runs on this Mac with a fake PATH and a local release folder.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/hyprpost-install-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT INT TERM

fake_bin="$tmp/bin"
release_dir="$tmp/release"
mkdir -p "$fake_bin" "$release_dir"

cat >"$fake_bin/uname" <<'EOF'
#!/bin/sh
case "${1:-}" in
    -s) echo Linux ;;
    -m) echo x86_64 ;;
    *) echo Linux ;;
esac
EOF
cat >"$fake_bin/getconf" <<'EOF'
#!/bin/sh
if [ "${1:-}" = GNU_LIBC_VERSION ]; then
    echo "glibc 2.39"
else
    exec /usr/bin/getconf "$@"
fi
EOF
cat >"$fake_bin/pgrep" <<'EOF'
#!/bin/sh
exit 1
EOF
cat >"$fake_bin/curl" <<'EOF'
#!/bin/sh
out="" url=""
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out=$2; shift 2 ;;
        -D) : >"$2"; shift 2 ;;
        -*) shift ;;
        *) url=$1; shift ;;
    esac
done
[ -n "$out" ] || exit 2
name=${url##*/}
[ -f "$FAKE_RELEASE_DIR/$name" ] || { echo "404 $url" >&2; exit 22; }
cp "$FAKE_RELEASE_DIR/$name" "$out"
EOF
chmod 755 "$fake_bin/uname" "$fake_bin/getconf" "$fake_bin/pgrep" "$fake_bin/curl"

release_name="Hyprpost-2027.1.0-linux-x86_64.AppImage"
cat >"$release_dir/$release_name" <<'EOF'
new hyprpost app
update: gh-releases-zsync|cstreil|hyprpost|latest|Hyprpost-*-linux-x86_64.AppImage.zsync
EOF
hash=$(shasum -a 256 "$release_dir/$release_name" | awk '{print $1}')
printf '%s  %s\n' "$hash" "$release_name" >"$release_dir/SHA256SUMS"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

run_installer() {
    home=$1
    shift
    (
        unset HYPERBOX_HOME HYPERBOX_VERSION HYPERBOX_FORCE HYPERBOX_UNINSTALL
        unset HYPERBOX_RELEASE_BASE_URL HYPERBOX_INSTALL_DIR HYPERBOX_BIN_DIR
        HOME="$home"
        XDG_DATA_HOME="$home/.local/share"
        XDG_CONFIG_HOME="$home/.config"
        HYPERBOX_INSTALL_DIR="$home/Applications"
        HYPERBOX_BIN_DIR="$home/.local/bin"
        HYPERBOX_RELEASE_BASE_URL="https://releases.test"
        FAKE_RELEASE_DIR="$release_dir"
        PATH="$fake_bin:/usr/bin:/bin:/usr/sbin:/sbin"
        NO_COLOR=1
        SHELL=/bin/sh
        export HOME XDG_DATA_HOME XDG_CONFIG_HOME HYPERBOX_INSTALL_DIR HYPERBOX_BIN_DIR
        export HYPERBOX_RELEASE_BASE_URL FAKE_RELEASE_DIR PATH NO_COLOR SHELL
        /bin/sh "$here/install.sh" "$@"
    )
}

old_files() {
    home=$1
    app=$2
    mkdir -p "$home/.local/share/applications" "$home/.local/share/dbus-1/services" \
        "$home/.local/share/icons/hicolor/256x256/apps" "$home/.config/autostart" \
        "$home/.local/bin" "$home/.hyperbox"
    printf 'old app\n' >"$app"
    printf '[Desktop Entry]\nTryExec=%s\nX-Hyperbox-AppImage=true\n' "$app" >"$home/.local/share/applications/email.hyperbox.Hyperbox.desktop"
    printf '[D-BUS Service]\nExec="%s" --background\n' "$app" >"$home/.local/share/dbus-1/services/email.hyperbox.Hyperbox.service"
    printf 'old icon\n' >"$home/.local/share/icons/hicolor/256x256/apps/email.hyperbox.Hyperbox.png"
    printf '[Desktop Entry]\nExec="%s" --background\n' "$app" >"$home/.config/autostart/email.hyperbox.Hyperbox.desktop"
    printf '[updates]\nlastRunVersion=0.1.96\n' >"$home/.hyperbox/settings.conf"
    printf 'original mail\n' >"$home/.hyperbox/mail.sqlite"
    ln -s "$app" "$home/.local/bin/hyperbox"
}

secure_original() {
    home=$1
    app=$2
    backup=$3
    mkdir -p "$backup"
    cp "$app" "$backup/app"
    cp "$home/.local/share/applications/email.hyperbox.Hyperbox.desktop" "$backup/entry"
    cp "$home/.local/share/dbus-1/services/email.hyperbox.Hyperbox.service" "$backup/service"
    cp "$home/.local/share/icons/hicolor/256x256/apps/email.hyperbox.Hyperbox.png" "$backup/icon"
    cp "$home/.config/autostart/email.hyperbox.Hyperbox.desktop" "$backup/autostart"
    cp "$home/.hyperbox/settings.conf" "$backup/settings"
    cp "$home/.hyperbox/mail.sqlite" "$backup/mail"
    printf '%s\n' "$(readlink "$home/.local/bin/hyperbox")" >"$backup/link"
}

assert_original_untouched() {
    home=$1
    app=$2
    backup=$3
    cmp -s "$app" "$backup/app" || fail "original AppImage changed"
    cmp -s "$home/.local/share/applications/email.hyperbox.Hyperbox.desktop" "$backup/entry" || fail "original desktop entry changed"
    cmp -s "$home/.local/share/dbus-1/services/email.hyperbox.Hyperbox.service" "$backup/service" || fail "original service changed"
    cmp -s "$home/.local/share/icons/hicolor/256x256/apps/email.hyperbox.Hyperbox.png" "$backup/icon" || fail "original icon changed"
    cmp -s "$home/.config/autostart/email.hyperbox.Hyperbox.desktop" "$backup/autostart" || fail "original autostart changed"
    cmp -s "$home/.hyperbox/settings.conf" "$backup/settings" || fail "original settings changed"
    cmp -s "$home/.hyperbox/mail.sqlite" "$backup/mail" || fail "original mail changed"
    [ "$(readlink "$home/.local/bin/hyperbox")" = "$(cat "$backup/link")" ] || fail "original link changed"
    [ ! -e "$home/.hyprpost" ] || fail "fresh install created the new profile"
}

# 1. An original Hyperbox install stays byte for byte, on install and on uninstall.
home="$tmp/original"
mkdir -p "$home/Applications"
orig_app="$home/Applications/Hyperbox.AppImage"
old_files "$home" "$orig_app"
backup="$tmp/original-backup"
cat >"$orig_app" <<'EOF'
original app
update: gh-releases-zsync|daedlock|hyperbox|latest|Hyperbox-*-linux-x86_64.AppImage.zsync
EOF
secure_original "$home" "$orig_app" "$backup"

out=$(run_installer "$home" 2>&1) || fail "install on original failed: $out"
case "$out" in *"The original Hyperbox"*"stays"*) ;; *) fail "no original-stays message: $out" ;; esac
[ -f "$home/Applications/Hyprpost.AppImage" ] || fail "Hyprpost was not installed"
cmp -s "$home/Applications/Hyprpost.AppImage" "$release_dir/$release_name" || fail "wrong new AppImage"
[ "$(readlink "$home/.local/bin/hyprpost")" = "$home/Applications/Hyprpost.AppImage" ] || fail "new link wrong"
assert_original_untouched "$home" "$orig_app" "$backup"

out=$(run_installer "$home" --uninstall 2>&1) || fail "uninstall on original failed: $out"
[ ! -e "$home/Applications/Hyprpost.AppImage" ] || fail "new AppImage stayed after uninstall"
[ ! -e "$home/.local/bin/hyprpost" ] || fail "new link stayed after uninstall"
assert_original_untouched "$home" "$orig_app" "$backup"
if printf '%s\n' "$out" | grep -Eq 'rm -rf.*\.hyperbox'; then
    fail "uninstall told to delete .hyperbox: $out"
fi
case "$out" in *"The original Hyperbox"*"stays"*) ;; *) fail "no original-stays message on uninstall: $out" ;; esac

# 2. A pre-rename fork AppImage and link are replaced on install.
home="$tmp/fork-install"
mkdir -p "$home/Applications"
old_app="$home/Applications/Hyperbox.AppImage"
old_files "$home" "$old_app"
cat >"$old_app" <<'EOF'
old fork app
update: gh-releases-zsync|cstreil|hyperbox|latest|Hyperbox-*-linux-x86_64.AppImage.zsync
EOF
out=$(run_installer "$home" 2>&1) || fail "install on fork failed: $out"
[ ! -e "$old_app" ] || fail "old fork AppImage stayed"
[ -f "$home/Applications/Hyprpost.AppImage" ] || fail "fork AppImage was not replaced"
cmp -s "$home/Applications/Hyprpost.AppImage" "$release_dir/$release_name" || fail "wrong fork replacement"
[ ! -e "$home/.local/bin/hyperbox" ] || fail "old fork link stayed"
[ "$(readlink "$home/.local/bin/hyprpost")" = "$home/Applications/Hyprpost.AppImage" ] || fail "new fork link wrong"

# 3. A pre-rename fork install is removed by --uninstall, including its launcher files.
home="$tmp/fork-uninstall"
mkdir -p "$home/Applications"
old_app="$home/Applications/Hyperbox.AppImage"
old_files "$home" "$old_app"
cat >"$old_app" <<'EOF'
old fork app
update: gh-releases-zsync|cstreil|hyperbox|latest|Hyperbox-*-linux-x86_64.AppImage.zsync
EOF
out=$(run_installer "$home" --uninstall 2>&1) || fail "uninstall on fork failed: $out"
[ ! -e "$old_app" ] || fail "fork old AppImage stayed"
[ ! -e "$home/.local/share/applications/email.hyperbox.Hyperbox.desktop" ] || fail "fork old entry stayed"
[ ! -e "$home/.local/share/dbus-1/services/email.hyperbox.Hyperbox.service" ] || fail "fork old service stayed"
[ ! -e "$home/.local/share/icons/hicolor/256x256/apps/email.hyperbox.Hyperbox.png" ] || fail "fork old icon stayed"
[ ! -e "$home/.config/autostart/email.hyperbox.Hyperbox.desktop" ] || fail "fork old autostart stayed"
[ ! -e "$home/.local/bin/hyperbox" ] || fail "fork old link stayed"

echo "install ownership: ok"
