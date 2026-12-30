# fork-0005: A panel under the menu bar item

Date: 2026-12-30. Status: accepted (owner). Extends docs/adr/0021 and docs/adr/fork-0003.

## Context
On Omarchy a click in the bar shows the unread mail and what is left of today (docs/adr/fork-0003). On macOS the menu bar item opened a menu with four lines. The owner wants the same view there.

## Decision
- **The same feed.** `crates/app/src/omarchy_bar.rs` makes the line; the app follows it itself (`OmarchyBar.follow`, `line`) and sends the same requests (`ask`). There is no socket on macOS.
- **The app's own window, not an NSMenu or NSPopover**: `MenuBarPanel.qml` in a frameless tool window that `Main.qml` makes at the first click. It has the kit's controls and the app's theme. `cpp/menubar_panel.mm` makes it a non-activating panel over every space and full screen app: it takes the keys, and the app in front stays in front.
- **A click opens the panel, a right click or a Control click the menu**, which stays as it was, with Quit.
- **New mail is a dot**, with the same rule as the color on Omarchy: unread mail that is newer than the newest mail at the last look. macOS tints the glyph in one color, so the dot is a view over the button. The glyph itself still says whether mail waits.

## Limits
- The item goes when Hyprpost quits, so there is no "Start Hyprpost".
- `N`, `M` and `C` are fixed in the panel as the letters of a menu are. They are not in the keymap.
- **Mail** and **Calendar** each show their view, also while the other one or the settings are open. The Omarchy widget has the same two buttons and keys. **Open Hyprpost** shows only while there is no account.
