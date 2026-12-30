# fork-0003: A widget in the Omarchy bar

Date: 2026-12-29. Status: accepted (owner). Extends docs/adr/fork-0002.

## Context
Omarchy's bar shows a tray icon behind an arrow, in one group with the icons of all other apps. The person cannot give it its own place, and a click can only show the window. Omarchy's own parts (network, sound, calendar) are widgets: they have a free place on the bar and a popup in the look of the desktop. The bar is one Quickshell process that loads plugins, folders of QML, from `~/.config/omarchy/plugins`.

## Decision
- **A plugin that the app carries** (`crates/app/data/omarchy-bar`, id `hyprpost.bar`; before the rename `hyperbox.bar`, migrated at the first start). The binary has its files. Settings › General › "Show in the Omarchy bar" writes them and runs Omarchy's own commands (`omarchy-bar put`, `omarchy-plugin-disable`). Hyprpost never changes the bar without that switch; at the start it only writes newer files where the plugin is installed.
- **The feed is a socket**, `bar.sock` in the profile's folder, open to this user only, as `agents.sock` is (docs/adr/0023). The app writes one JSON object on a line when something changed, and makes it only while a widget is connected. A widget sends what the person chose.
- **Little goes out**: sender, subject and date of five unread threads, and title, time and place of the events of today and the first of tomorrow. No message text, no address book, no credentials. A video link stays in the app: the widget names the event, and the app opens the link when it is a web link.
- **Text is untrusted.** The app makes it one line without control characters, and the widget shows it as plain text only.
- **New mail is a color, not a number** (owner). The icon takes the bar's urgent color when an unread thread of the Unified Inbox is newer than the newest mail that was there when the popup was last open. The date of the mail counts, not the time of the look: mail takes a moment to arrive. The mark is in `omarchy-bar.json`; on the first run nothing is new.
- **One icon at a time.** While a widget is connected, the tray item has the status Passive, which the bar leaves out. It stays registered, so closing the window keeps Hyprpost running, and it comes back when the widget is gone for 4 seconds (the shell can start again).
- **Each version of the code has its own folder** (`code-<hash>` in the plugin's folder, 2026-12-30). The shell keeps the code of a path until it starts again, also after a reload of its plugins, and an update of Hyprpost comes after the login. A new path is new code, so the changed widget shows at once. The app removes the older folders.

## Limits
- For a moment after an update of Hyprpost the older widget reads the new feed, so the feed only ever gains fields.
- One Hyprpost feeds the widget: the profile whose switch was used last (the setting `home` of the widget).
- The tray icon is still there on a bar that does not leave out Passive items.
