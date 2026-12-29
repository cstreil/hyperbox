# Report a bug

Thank you for your report. This page tells you what to put in it, where Hyprpost keeps its log and crash files, and what to remove from them before you attach them.

Hyprpost is an independent fork of [Hyperbox](https://github.com/daedlock/hyperbox) by Hossam Saraya, not affiliated with him, Hyprland or Omarchy, under GPL-3.0-or-later. Report problems of this fork in [this fork's issues](https://github.com/cstreil/hyprpost/issues/new?template=bug_report.yml), not in the original project: a problem of the original Hyperbox goes to [the original project](https://github.com/daedlock/hyperbox/issues).

Open the report on [GitHub](https://github.com/cstreil/hyprpost/issues/new?template=bug_report.yml), or use **Settings → About → Report a problem**: then the form already has your version, install type and system. Issues are public: everybody can read what you attach.

## What to include

- The Hyprpost version. Open **Settings → About**. The first line of the log also shows it.
- How you installed Hyprpost: a release download of this fork (macOS or Linux), or a source build.
- Your system and its version: your distribution and your desktop (for example, Fedora 43 and GNOME on Wayland), your macOS version, or your Windows version.
- The type of the account: Gmail, Microsoft (Outlook or Microsoft 365), Fastmail, iCloud, Yahoo, Proton Mail Bridge, or another IMAP server. Do not give the address.
- The steps that cause the problem, what you expected, and what Hyprpost did.

## Where the files are

Each profile has its own folder. The release app (the AppImage, the AUR package, the macOS app, the Windows app, a release build) and a debug build (the Devel profile) never share files.

| Profile | Folder |
| --- | --- |
| Release app | `~/.hyprpost/logs/` (moved from `~/.hyperbox/logs/` at the first start; on Windows: `%USERPROFILE%\.hyprpost\logs\`) |
| Debug build (Devel profile) | `~/.hyprpost-devel/logs/` |
| `HYPERBOX_HOME` is set | `$HYPERBOX_HOME/logs/` |

The folder holds these files:

- `hyprpost.log`: the log of the current and the last starts. At 1 MiB it becomes `hyprpost.log.1`, and Hyprpost keeps 3 old files (`hyprpost.log.1` to `hyprpost.log.3`) (before the rename: `hyperbox.log`).
- `crash-<date>-<time>.txt`: one crash report for each panic, with the message, the place in the code, a backtrace, the version and your system. Hyprpost keeps the 5 newest reports. When Hyprpost stopped suddenly, attach the newest report.
- `hang-<date>-<time>.txt`: one hang report each time the window did not answer for 5 seconds, with the version, your system, the stack of the window's thread and the state of each thread. When the window answers again, the report says after how long. Hyprpost keeps the 5 newest reports. When Hyprpost froze, attach the newest report.
- `native-<number>.txt`: the stack of a crash in the C++ parts (Qt), when Hyprpost ended with a signal such as a segmentation fault (on Windows: an unhandled exception). The log at the next start shows it frame by frame. When Hyprpost stopped suddenly and no `crash-` report is new, attach the newest one.
- The `.stack` and `modules-<number>.txt` files hold the same stacks as addresses and the list of loaded libraries; they hold no mail data.

The log also has the messages of Qt, of the QML user interface and of the mail reader's web engine (their lines show `qt:`).

Hyprpost also writes each log line to stderr. On Linux, when your desktop starts Hyprpost, these lines go to the journal: `journalctl --user -b | grep -i hyprpost`.

## Get more detail

The `RUST_LOG` environment variable sets how much Hyprpost logs. The default is `info`.

1. Quit Hyprpost fully: press Ctrl+Q, or use **Quit Hyprpost** in the tray menu. Closing the window is not sufficient, because Hyprpost continues to run in the background, and a new start only opens the running copy.
2. Start Hyprpost from a terminal with more logging:

   ```sh
   RUST_LOG=debug hyprpost
   ```

   For the AppImage, use the path of the file, for example `RUST_LOG=debug ~/Applications/Hyprpost.AppImage`. On Windows, in PowerShell: `$env:RUST_LOG="debug"; & "$env:LOCALAPPDATA\Hyperbox\current\hyperbox.exe"`. For a source build, use `RUST_LOG=debug python3 tools/hb.py run`.
3. Do the steps that cause the problem again.
4. Quit Hyprpost and attach `hyprpost.log`.

To get more detail from one part only, give its crate, for example `RUST_LOG=info,hyperbox_sync=debug`. `RUST_LOG=info,qt=debug` adds Qt's debug lines. `HYPERBOX_DEBUG_NOTIFY=1` logs each decision about desktop notifications.

## Remove personal data first

Before Hyprpost writes a line, it removes mail addresses, the path and query of web addresses, passwords and tokens after their names, long server ids, and your home folder (it shows `~`). This does not find everything. Read each file before you attach it, and remove:

- names of people, and the names of your folders, labels and calendars;
- subjects or parts of messages, if an error shows them;
- the name of your company's mail server, if you do not want to show it;
- anything else that you do not want to make public.

Replace a removed value with a word such as `<removed>`, so that it is clear that a value was there.
