# Install

## Hyprpost (cstreil/hyprpost)

Hyprpost is an independent fork of Hyperbox by Hossam Saraya, not affiliated with him, Hyprland or Omarchy, under GPL-3.0-or-later. This repository (`cstreil/hyprpost`) publishes releases for Linux x86_64, Linux aarch64 and macOS arm64. Install from this fork's releases:

```sh
curl -fsSL https://github.com/cstreil/hyprpost/releases/latest/download/install.sh | sh
```

On Arch Linux and Omarchy, `install.sh` installs the fork's AppImage; the fork has no AUR package. `https://hyperbox.email/install.sh` and `https://hyperbox.email/install.ps1` belong to the original project (`daedlock/hyperbox`) and do not install Hyprpost. The sections for AUR, Homebrew, Scoop, winget and Windows describe the original Hyperbox and are not part of Hyprpost's releases; the Nix flake builds Hyprpost's source.

### Coming from Hyperbox

- **The original Hyperbox (upstream, `0.1.x`) stays untouched.** Hyprpost has the same old system names as the original, so it leaves the original's data folder `~/.hyperbox`, its AppImage, its `Hyperbox.app`, its links, its keychain/Secret Service items and its launcher files exactly as they are, and starts beside it with its own folder `~/.hyprpost`. `install.sh` replaces `~/Applications/Hyperbox.AppImage`, `~/.local/share/hyperbox/Hyperbox.AppImage`, `/Applications/Hyperbox.app` or `~/.local/bin/hyperbox` only when that file is this fork's: an AppImage names `cstreil` in its update information, and a macOS bundle's version is a calendar version (not `0.1.x`). The same applies to `--uninstall`, which leaves the original's app, link and launcher files and never tells you to delete `~/.hyperbox`. An upstream AppImage in another folder is not touched and keeps updating from upstream; remove it to keep one copy if you do not want both. Upstream's AUR package `hyperbox-bin` is not replaced: pacman updates it to upstream releases. `install.sh` stops when it finds it and shows how to remove it (`sudo pacman -R hyperbox-bin`); `--force` installs beside it.
- **From this fork before the name change (`Hyperbox 2026.12.x`):** the app updates itself from this repository as before. The first start of Hyprpost moves the profile folder from `~/.hyperbox` to `~/.hyprpost` only when the old folder is proved to be this fork's (`settings.conf` has `appearance/afterRemoval` or `appearance/language`, or `updates/lastRunVersion` is a calendar version 2026 or later or a local fork build `0.0.0-<hash>`). An original `0.1.x` folder or an unclear folder is left untouched and Hyprpost starts with a fresh `~/.hyprpost`. For a moved fork folder it copies the account secrets to the new keyring name only then (the old items stay), moves the launcher files, the start-at-login entry and the Omarchy bar widget, and removes old launcher files only when they name the running program or a path that no longer exists. On macOS the bundle ID changes from `email.hyperbox.Hyperbox` to `app.hyprpost.Hyprpost`: macOS asks once for Keychain access to the old secrets, and Notifications and "Open at login" may need to be enabled again in System Settings. `install.sh` moves a fork `~/Applications/Hyperbox.AppImage` to `~/Applications/Hyprpost.AppImage`, replaces `~/.local/bin/hyperbox` with `~/.local/bin/hyprpost`, and moves `/Applications/Hyperbox.app` to `/Applications/Hyprpost.app`. Mail, settings and secrets stay.

Hyperbox runs on Linux (x86_64; aarch64 in beta), on macOS (Apple silicon and Intel, macOS 15 and later) and on Windows (x64, Windows 10 version 1903 and later; ARM64 in beta) upstream. Hyprpost publishes Linux x86_64, Linux aarch64 and macOS arm64. Each release is on this fork's [releases page](https://github.com/cstreil/hyprpost/releases) (original project: [daedlock/hyperbox](https://github.com/daedlock/hyperbox/releases)), with a `SHA256SUMS` file. The channels are in [ADR 0017](adr/0017-distribution-and-updates.md).

## Nightly builds

A nightly build has the newest features and fixes first, and new bugs too: it passed the automatic tests, but nobody tested it by hand. In Hyprpost, open Settings › General › Updates and set **Version** to **Nightly**. Hyprpost downloads the newest nightly build, installs it when you quit, and then updates itself to each new one. Your mail and settings stay.

To go back, set **Version** to **Stable**. Hyprpost downloads the stable version, also when it is older than your nightly build, and installs it when you quit. Your mail and settings stay. Sometimes a nightly build changes the mail data so that the current stable version cannot open it: the setting then says so, and Hyprpost installs the next stable version when it is out.

The setting is not in a Hyprpost that a package manager updates: nightly builds are only for an app that updates itself. It is also not in the original Hyperbox 0.1.84 or older. There, download the file for your system from the [nightly release](https://github.com/daedlock/hyperbox/releases/tag/nightly) and install it over your normal Hyperbox.

## One line (Linux and macOS)

```sh
curl -fsSL https://github.com/cstreil/hyprpost/releases/latest/download/install.sh | sh
```

The installer (`packaging/install.sh`, attached to each release; the fork's `releases/latest/download/install.sh` is the latest one, without `hyperbox.email`) does these steps for your user. It never uses `sudo` without asking you, and does not run as root.

1. It finds your system and architecture. On a Mac it installs the DMG's app (see **macOS**); the fork builds macOS arm64 only. On a Mac it takes the build of the Mac's hardware, also from a Terminal that runs under Rosetta. It stops with a clear message on a system without glibc: Linux x86_64 needs glibc 2.35 (Ubuntu 22.04, Debian 12, Fedora 36 and later have it); Linux aarch64 needs glibc 2.39 (Ubuntu 24.04, Debian 13, Fedora 40 and later have it).
2. It downloads `SHA256SUMS` and the release's AppImage (`Hyprpost-YYYY.M.N-linux-<arch>.AppImage`; `<arch>` is `x86_64` or `aarch64`. Each release file names its version, and the installer shows it), and stops if the checksum is wrong. A file that is installed and correct is not downloaded again.
3. It installs the AppImage as `~/Applications/Hyprpost.AppImage` (the usual place for AppImages, a folder you can write to, so the app updates itself there) and links `~/.local/bin/hyprpost` to it. A fork AppImage of the old name (`Hyperbox.AppImage`, with `cstreil` in its update information) at that folder or in `~/.local/share/hyperbox` moves there, and the old `~/.local/bin/hyperbox` link is replaced; an original Hyperbox AppImage and link stay where they are and the installer says so. The installer looks only at that file: an older one is updated, the same one repaired, a newer one (an older `--version`) left as it is. It does not look for AppImages in other places: those are yours. An AppImage that you start from any folder adds that path to your launcher.
4. It runs `Hyprpost.AppImage --register`, which writes the desktop entry, the D-Bus service file and the icons and exits, so Hyprpost is in your launcher before the first start, and removes the launcher files of the old name. (Upstream's AppImages of 0.1.0 and 0.1.1 do not have `--register`; with them, the first start does this.)
5. It checks what the AppImage needs from the system: FUSE (it shows the package for apt, dnf, zypper or pacman), the libraries (like `ldd`).
6. It tells you when `gapplication` (GLib) is missing: the launcher entry uses it to open a running Hyprpost at once (a few ms); without it, a launch starts the AppImage, which hands over to the running Hyprpost (seconds). Debian and Ubuntu: `libglib2.0-bin`; Fedora and Arch: `glib2`; openSUSE: `glib2-tools`.
7. On Arch Linux, it stops if upstream's AUR package `hyperbox-bin` is installed and shows how to remove it; otherwise it installs the AppImage (see **Coming from Hyperbox**). It tells you how to put `~/.local/bin` on your `PATH` (bash, zsh, fish) when it is not there.

Options (after `sh -s --`):

| Option | What |
| --- | --- |
| `--version YYYY.M.N` (or `HYPERBOX_VERSION=YYYY.M.N`) | Install that release, not the latest (fork releases are calendar versions, for example `2026.12.0`). The app then updates itself to the latest. |
| `--uninstall` | Remove the AppImage, the link, and the launcher entry, D-Bus service file, icons and start-at-login entry that this AppImage wrote; it also removes waiting updates and asks before it removes the AppArmor profile. Your mail, settings and secrets stay; it shows where they are. |
| `--force` | Install the AppImage also when upstream's AUR package `hyperbox-bin` is installed. |
| `--help` | The options. |

Environment variables (all optional):

| Variable | What |
| --- | --- |
| `HYPERBOX_VERSION=YYYY.M.N` | The same as `--version`. |
| `HYPERBOX_RELEASE_BASE_URL` | A mirror of `https://github.com/cstreil/hyprpost/releases` with the same layout: `latest/download/<file>` and `download/vYYYY.M.N/<file>`, each folder with its `SHA256SUMS`. A local folder works as `file:///path` (curl). |
| `HYPERBOX_INSTALL_DIR` | The AppImage's folder (default `~/Applications`). It must be a folder you can write to, or the app cannot update itself. On macOS: the folder of `Hyprpost.app` (default `/Applications`, or `~/Applications` when `/Applications` is not yours). |
| `HYPERBOX_BIN_DIR` | Where the `hyprpost` link goes (default `~/.local/bin`). |
| `NO_COLOR=1` | No colors and no animation. |

A relative folder is taken from the current folder, and trailing slashes are removed. Give `--uninstall` the same `HYPERBOX_INSTALL_DIR` and `HYPERBOX_BIN_DIR`, for example:

```sh
curl -fsSL https://github.com/cstreil/hyprpost/releases/latest/download/install.sh | HYPERBOX_INSTALL_DIR=~/.local/opt/hyprpost sh
```

Run the installer again to update or repair an install. For example, to remove Hyprpost:

```sh
curl -fsSL https://github.com/cstreil/hyprpost/releases/latest/download/install.sh | sh -s -- --uninstall
```

The other ways:

| System | Package |
| --- | --- |
| Arch Linux and Arch-based (Manjaro, EndeavourOS, CachyOS) | The fork's AppImage, by `install.sh` or by hand (no AUR package in the fork) |
| NixOS, or Nix on any Linux | The flake (see **Nix**) |
| Ubuntu 22.04 and later, Debian 12 and later, Fedora 36 and later (x86_64); Ubuntu 24.04 and later, Debian 13 and later, Fedora 40 and later (aarch64) | AppImage, by `install.sh` or by hand |
| macOS 15 and later, Apple silicon | The DMG, by `install.sh` or by hand (Homebrew is upstream only) |
| Windows 10 (1903) and later, x64 | Upstream only: the fork does not build Windows (see **Windows**) |

## Arch Linux (AUR, upstream only)

The fork does not publish an AUR package; use the AppImage (**One line** or **AppImage by hand**). Upstream's package:

```sh
yay -S hyperbox-bin        # or: paru -S hyperbox-bin
```

The package holds the same files as upstream's AppImage, with its own Qt, in `/opt/hyperbox`, and installs the desktop entry, the D-Bus service file and the icons. pacman updates it to upstream releases; the app does not update itself.

## Nix

```sh
nix profile install github:cstreil/hyprpost
```

The repo is a flake (`flake.nix`, `nix/package.nix`) for x86_64 and aarch64 Linux. Nix builds Hyprpost from source with the Qt of nixpkgs (nixos-unstable, Qt 6.12), so the first install compiles for a while. The build has no updater: `nix profile upgrade hyprpost` updates it, and About says so. To install a release, name its tag: `github:cstreil/hyprpost/v2026.12.0`.

On NixOS, add the flake to your configuration's inputs:

```nix
inputs.hyprpost.url = "github:cstreil/hyprpost";
# in your configuration:
environment.systemPackages = [ inputs.hyprpost.packages.${pkgs.system}.default ];
```

Sign-in: IMAP accounts and Microsoft (Outlook, Microsoft 365) work as in the releases. Gmail's one-click sign-in is only in release builds of the original Hyperbox: they carry its Google client, whose secret stays out of the public source. Hyprpost has no built-in Google client, so the Gmail sign-in stops and offers "Use an app password" (a Google app password, with 2-Step Verification on); that page also offers "Use your own Google app" (a "Desktop app" client from Google Cloud, with its JSON file). Or use the AppImage.

On a Linux that is not NixOS, a program from Nix does not find the system's graphics drivers, and Hyprpost then draws with the processor, which is slower: start it through [nixGL](https://github.com/nix-community/nixGL), for example `nix run --impure github:nix-community/nixGL -- hyprpost`, or use the AppImage there.

`overlays.default` adds `pkgs.hyprpost` for an overlay setup. The package installs the desktop entry, the D-Bus service file, the icons and the AppStream entry.

## AppImage by hand (Ubuntu, Debian, Fedora and others)

1. Download `Hyprpost-YYYY.M.N-linux-<arch>.AppImage` from the [releases page](https://github.com/cstreil/hyprpost/releases), where `<arch>` is `x86_64` or `aarch64`. The file name gives the version. Linux aarch64 needs glibc 2.39 (Ubuntu 24.04, Debian 13, Fedora 40 and later); Linux x86_64 needs glibc 2.35 (Ubuntu 22.04, Debian 12, Fedora 36 and later).
2. Put it in a folder that stays, for example `~/Applications`, as `Hyprpost.AppImage`, and make it executable. The app updates this file in place and keeps its name, so a name with a version would soon be wrong:

   ```sh
   mkdir -p ~/Applications && mv ~/Downloads/Hyprpost-*-linux-*.AppImage ~/Applications/Hyprpost.AppImage
   chmod +x ~/Applications/Hyprpost.AppImage
   ```

3. Start it once: `~/Applications/Hyprpost.AppImage`. The first start adds Hyprpost to your launcher: it writes the desktop entry, the D-Bus service file and the icons in `~/.local/share` with the AppImage's path, and moves the files of an earlier Hyperbox install. When you move the AppImage, start it once from its new place.

The AppImage brings its own Qt. It has no browser engine: Hyprpost draws HTML mail itself ([ADR 0022](adr/0022-mail-pages-drawn-by-the-app.md)). It needs FUSE to mount itself: Ubuntu 22.04 and later have it. If it does not start and says FUSE is missing, install `fuse3` (Ubuntu and Debian: `sudo apt install fuse3`; Fedora: `sudo dnf install fuse3`). It does not need `libfuse2`.

### Updates

The AppImage updates itself. It looks for a new version at start and every 6 hours (one request to the releases of `cstreil/hyprpost`), downloads it in the background, and replaces the AppImage file when Hyprpost quits. If Hyprpost did not quit (for example, you logged out), the next start puts the new version in place first. The file keeps its name and its folder, so the launcher entry and the AppArmor profile stay right. If the AppImage is in a folder that you cannot write to, the update asks for your password (`pkexec`). Downloads wait in the hidden folder `.hyprpost-updates` next to the AppImage, so the new version replaces the old one in one step: a full disk or a power cut leaves the old version whole. When you cannot write to that folder, or its path has one of the characters `[ ] * ?`, they wait in `~/.hyprpost/updates`. When you move the AppImage, you can delete the old `.hyprpost-updates`.

An AppImage manager (AppManager, AppImageUpdate) can update the file too: the AppImage names its version and its update source. You need no manager for updates.

### Remove the AppImage

```sh
rm ~/Applications/Hyprpost.AppImage
rm -rf ~/Applications/.hyprpost-updates ~/.hyprpost/updates /var/tmp/velopack/Hyprpost
rm ~/.local/share/applications/app.hyprpost.Hyprpost.desktop ~/.local/share/dbus-1/services/app.hyprpost.Hyprpost.service
```

Your mail data and settings stay in `~/.hyprpost` (moved from `~/.hyperbox` at the first start only when that folder was this fork's). Do not remove `~/.hyperbox` if the original Hyperbox is installed or was installed: that folder belongs to the original. If Hyprpost moved your old fork folder, the old launcher files are removed automatically once they name a path that no longer exists; check `~/.local/share/applications/email.hyperbox.Hyperbox.desktop` and `~/.local/share/dbus-1/services/email.hyperbox.Hyperbox.service` only before deleting an entry that names your old fork AppImage (an original entry stays).

## macOS

Hyprpost for macOS is a disk image with `Hyprpost.app` inside: `Hyprpost-YYYY.M.N-macos-arm64.dmg` for Apple silicon. The fork builds arm64 only; upstream also has `Hyperbox-X.Y.Z-macos-x86_64.dmg` for an Intel Mac. It brings its own Qt. It needs macOS 15 or later.

- **One line:** `curl -fsSL https://github.com/cstreil/hyprpost/releases/latest/download/install.sh | sh` downloads the DMG, checks it against `SHA256SUMS`, moves `Hyprpost.app` to `/Applications` (replacing an old `Hyperbox.app` of this fork, whose version is a calendar version; an original `0.1.x` `Hyperbox.app` and its link stay untouched) and links `~/.local/bin/hyprpost` to it. `sh -s -- --uninstall` removes Hyprpost (and a fork's old `Hyperbox.app`) and leaves the original's app, link and files alone.
- **Homebrew (upstream only):** `brew install --cask daedlock/tap/hyperbox` takes the cask from upstream's tap ([daedlock/homebrew-tap](https://github.com/daedlock/homebrew-tap)); each upstream release updates it. Hyprpost has no tap. The app updates itself, so `brew upgrade` leaves it alone; `brew uninstall --cask hyperbox` removes it, and `--zap` also removes your mail and settings of the original Hyperbox (`~/.hyperbox`). Homebrew downloads with a quarantine mark, so the first open asks as below.
- **By hand:** open the DMG from the fork's [releases page](https://github.com/cstreil/hyprpost/releases) and drag Hyprpost to Applications. The file name gives the version.

The first open: the fork's releases are signed with the owner's Apple Development certificate on the fork's Mac, not notarized by Apple (the Apple Developer Program is an open point in [ADR 0017](adr/0017-distribution-and-updates.md); the signing steps are in docs/release.md). The one-line installer downloads with `curl`, which sets no download quarantine, so the app opens at once. A DMG from the browser is quarantined: the DMG opens, and at the app's first open macOS says it cannot verify it. Click Done, then allow it in System Settings › Privacy & Security › Open Anyway, and open it again. To skip this, run the one-line installer after the drag: it checks the installed copy and takes the quarantine off. This happens once: the app's own updates keep the same designated requirement, so they need no second allow and keep the keychain access and the permissions you gave. The certificate lasts about one year. When the owner renews it, the release script checks that the designated requirement is still the same; if it changed, the Keychain asks once for the saved account secrets and permissions may need approval once (docs/release.md). The change from Hyperbox to Hyprpost changes the bundle ID once: macOS asks once for the old Keychain secrets, and Notifications and "Open at login" may need to be enabled again.

What works as on Linux: the account secrets go in the login keychain (Keychain Access shows them under `app.hyprpost.Hyprpost`; the secrets from before the rename stay under `email.hyperbox.Hyperbox`); notifications come through Notification Center (macOS asks you to allow them at the first start; the app's banners and sounds are in System Settings › Notifications › Hyprpost); the Unified Inbox's new-mail count is the Dock badge; closing the window keeps Hyprpost running, and a click on the Dock icon brings it back; "Open at login" in Settings › Notifications adds Hyprpost to the login items; a `mailto:` link in the browser starts a new message when Hyprpost is the default mail app (System Settings › Desktop & Dock › Default email app, or Mail › Settings › General). The app follows the system appearance (light or dark) and the accent colour.

Updates: the app looks for a new version at start and every 6 hours, downloads it in the background, and replaces `Hyprpost.app` when Hyprpost quits ([ADR 0017](adr/0017-distribution-and-updates.md)).

To remove Hyprpost by hand: move `Hyprpost.app` to the Bin. Your mail and settings stay in `~/.hyprpost` (moved from `~/.hyperbox` at the first start only when that folder was this fork's); `~/.hyperbox` of the original stays. The secrets stay in the keychain.

## Windows

Upstream only: the fork does not build or publish Windows. Upstream's page is the [releases page](https://github.com/daedlock/hyperbox/releases).

Hyperbox for Windows is an installer, `Hyperbox-X.Y.Z-windows-x86_64-Setup.exe`, on upstream's [releases page](https://github.com/daedlock/hyperbox/releases). It brings its own Qt, and the Microsoft C++ runtime when the PC does not have it. It needs Windows 10 (version 1903) or later on an x64 PC. For an ARM PC (Windows 11 on ARM, such as a Snapdragon laptop) there is `Hyperbox-X.Y.Z-windows-arm64-Setup.exe` and its portable zip; it is a beta: it is built and checked like the x64 one, but not yet tested on an ARM device.

The installer puts Hyperbox in your user's folder (no administrator) and adds it to the Start menu and the desktop.

**One line in PowerShell** (`packaging/install.ps1`, a file of each release; Windows PowerShell 5.1, which Windows 10 and 11 have):

```powershell
irm https://hyperbox.email/install.ps1 | iex     # upstream only
```

1. It finds the processor of Windows itself (x64, or ARM64), also from a PowerShell that runs under x64 emulation on an ARM PC, and checks the Windows version (10 version 1903 or later; Windows 11 for ARM64).
2. It downloads `SHA256SUMS` and the release's `Hyperbox-X.Y.Z-windows-<arch>-Setup.exe`, and stops if the checksum is wrong.
3. It runs Setup.exe with no dialogs (`--silent`). An installed Hyperbox of the same or a newer version stays as it is.

The options are environment variables, because `iex` passes no arguments: `$env:HYPERBOX_VERSION = 'X.Y.Z'` installs that release, `$env:HYPERBOX_UNINSTALL = '1'` removes Hyperbox (the mail, settings and secrets stay), `$env:HYPERBOX_FORCE = '1'` installs again, `$env:HYPERBOX_RELEASE_BASE_URL` names a mirror of the releases. A Setup.exe that the script downloads has no "downloaded from the internet" mark, so SmartScreen does not ask.

**Scoop:** the portable build from Hyperbox's bucket ([daedlock/scoop-bucket](https://github.com/daedlock/scoop-bucket)); each release updates it. It adds Hyperbox to the Start menu (Scoop Apps) and a `hyperbox` command.

```powershell
scoop bucket add hyperbox https://github.com/daedlock/scoop-bucket
scoop install hyperbox/hyperbox
```

The app updates itself in its folder; `scoop update hyperbox` also updates it, and `scoop uninstall hyperbox` removes it (your mail and settings stay).

To use Hyperbox with no install, download `Hyperbox-X.Y.Z-windows-x86_64-Portable.zip` (or `windows-arm64`) from the same page, unzip it to a folder you can write to, and start `Hyperbox.exe`. It updates itself in that folder.

The first start: the releases do not have a code signing certificate from a known publisher yet ([ADR 0028](adr/0028-windows-platform-layer.md)), so SmartScreen can say "Windows protected your PC". Click More info, then Run anyway. This happens once: the app's own updates need no second allow.

What works as on Linux: the account secrets go in the Credential Manager (Control Panel › Credential Manager › Windows Credentials, under `email.hyperbox.Hyperbox`); notifications are Windows notifications (their settings are in Settings › System › Notifications › Hyperbox); the icon in the notification area shows the inbox state, and the taskbar button shows the new-mail count; closing the window keeps Hyperbox running in the notification area; "Open at login" in Settings › Notifications adds Hyperbox to the startup apps; a `mailto:` link starts a new message when Hyperbox is the default mail app (Settings › Apps › Default apps › Hyperbox, or the button in Hyperbox's Settings). The app follows the Windows light or dark mode and the accent colour.

Updates: the app looks for a new version at start and every 6 hours, downloads it in the background, and installs it when Hyperbox quits ([ADR 0017](adr/0017-distribution-and-updates.md)).

To remove Hyperbox: Settings › Apps › Installed apps › Hyperbox › Uninstall. Your mail and settings stay in your user folder's `.hyperbox`; the secrets stay in the Credential Manager.

## Keyring (Linux)

Hyprpost keeps account passwords and sign-in tokens in the Secret Service keyring (on macOS: the login keychain; on Windows: the Credential Manager; both with nothing to set up). The first start after the rename copies the items of the old name (`application=hyperbox`) to `application=hyprpost` only when Hyprpost moved this fork's old profile folder; the old items stay and an original Hyperbox's items are never read or touched. GNOME and KDE Plasma start one. On a tiling window manager (Sway, Hyprland, i3, niri) or another desktop without one, install and start a keyring before you add an account:

- `gnome-keyring`: start it with your session, for example `exec gnome-keyring-daemon --start --components=secrets` in your compositor's config, or through PAM (see your distribution's wiki);
- or KeePassXC with "Secret Service integration" on.

The tray icon needs a StatusNotifierItem tray (Waybar's `tray` module, KDE, GNOME with the AppIndicator extension). Notifications need a notification service (mako, dunst, swaync, the desktop's own).

## Install a source build for your user

Run these lines from the project root after `cargo build --release -p hyperbox --bin hyprpost`. They install the binary, the desktop entry, the D-Bus service file and the icons:

```sh
bin_dir="$HOME/.local/bin"
data_dir="${XDG_DATA_HOME:-$HOME/.local/share}"
install -Dm755 target/release/hyprpost "$bin_dir/hyprpost"
install -Dm644 crates/desktop/data/app.hyprpost.Hyprpost.desktop "$data_dir/applications/app.hyprpost.Hyprpost.desktop"
sed "s|/usr/bin/hyprpost|$bin_dir/hyprpost|" crates/desktop/data/app.hyprpost.Hyprpost.service | install -Dm644 /dev/stdin "$data_dir/dbus-1/services/app.hyprpost.Hyprpost.service"
mkdir -p "$data_dir/icons" && cp -r crates/desktop/data/icons/hicolor "$data_dir/icons/"
update-desktop-database "$data_dir/applications"
```

`$bin_dir` must be on your desktop session's `PATH` for launchers that run `Exec=hyprpost`. An AppImage does not replace this desktop entry: remove it first if you change to the AppImage.

The icons are the app icon at 16 to 512 px and as an SVG (`scalable`), and the tray glyphs (`symbolic`). They replace the icons of an earlier install.

### Why each file

- **The desktop entry** is `DBusActivatable`. A launcher or dock reaches a running Hyprpost over D-Bus and opens its window at once. When Hyprpost does not run, the bus starts it ([ADR 0009](adr/0009-background-process-and-launcher.md)).
- **Mail links.** The desktop entry says Hyprpost opens `mailto:` links (`MimeType=x-scheme-handler/mailto`): a mail link in a browser or another app then starts a new message in Hyprpost. To make Hyprpost the default for mail links, run `xdg-mime default app.hyprpost.Hyprpost.desktop x-scheme-handler/mailto` (or choose it in your desktop's default apps).
- **The `hyprpost:` link.** The desktop entry handles `x-scheme-handler/hyprpost`. After a Google or Microsoft sign-in, the browser page's "Open Hyprpost" button opens `hyprpost://return`, which brings the running Hyprpost to the front. `update-desktop-database` (from `desktop-file-utils`) lets `xdg-open` find the handler.
- **The portal** uses the desktop entry to identify Hyprpost for notifications, the background permission and start at login.
- **The tray icon** is the one-color glyph: a box with paper inside while new mail waits, an empty box when the inbox is clear. The desktop gives the installed symbolic icon its panel's text color. Without the installed icons, the glyph is white on a dark desktop and black on a light one.

Closing the window keeps Hyprpost running with its tray icon. Quit from the tray menu or with <kbd>Ctrl</kbd>+<kbd>Q</kbd>.
