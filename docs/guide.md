# User guide

How to use the parts of Hyprpost that need more than one line. For a first look, run the demo: `cargo run -- --demo`.

## Google Calendar

Open **Calendar** in the app rail and select your Gmail or Google Workspace account. Click **Connect** next to its address and approve read-only calendar access in your browser. This also works when the account uses a Gmail IMAP app password. Each account has its own calendar permission.

Choose **Day**, **Week**, **Month** or **Agenda** to see your primary and shared calendars. Click an event to see guests and join a meeting. Click or drag an empty time slot in Day or Week to create an event. Add guests by email and select **Add Google Meet** if needed. Open an event you organize and choose **Edit** to change its details or guest list.

**Agenda** lists the days with events under each other, with today at the top when it opens. Days without events become one line. Scroll to load earlier and later days up to the ends of the synced calendar. Use <kbd>J</kbd> and <kbd>K</kbd> or the arrow keys to move between events, <kbd>Enter</kbd> to show the details, <kbd>E</kbd> to edit and <kbd>Delete</kbd> to delete. Open invitations show **Reply** and have a hollow color bar.

The first save asks for Google permission to write events. Saving guest changes sends invitation updates through Google. Open a new date range or choose **Refresh calendars** to fetch changes. You can read previously fetched dates offline. Saving changes currently requires a connection.

Choose **Does not repeat** in the new-event card to set a repeat schedule. For a custom schedule, choose the interval and when it ends. To act on an existing event, open its card, right-click it, or focus it and press <kbd>Shift</kbd>+<kbd>F10</kbd>. Invited guests can answer Yes, Maybe or No. Organizers can delete one occurrence, this and following occurrences, or the whole series. Removing an invitation from your own calendar is a separate action. For a future-only response on an open-ended invitation that has already started, use **Open in Google Calendar**. Hyprpost can apply the response directly to a finite invitation with up to 730 outstanding changes.

For a development build, enable the **Google Calendar API** in the Google Cloud project that owns your desktop OAuth client (see [Sign-in clients](../CONTRIBUTING.md#sign-in-clients-for-source-builds)). The app uses the same desktop client as Gmail sign-in. If the OAuth app is in Testing, use an account listed under its test users. [Google Calendar API setup](https://developers.google.com/workspace/calendar/api/quickstart/python#enable_the_api)

## View original

See a message exactly as it was sent: open its **More actions** menu and choose **View original**, or press <kbd>Ctrl</kbd>+<kbd>U</kbd>. Hyprpost downloads the original from your server and shows it in a window with four tabs:

- **Source**: the headers and the body with colors. <kbd>Ctrl</kbd>+<kbd>F</kbd> finds text, **Copy source** copies all of it, and **Save as .eml** saves it as a file that other mail apps open.
- **Parts**: each part of the message with its type, size and encoding. Preview a part, or save it.
- **Authentication**: what your server found when it checked the sender (SPF, DKIM and DMARC), in plain words. Hyprpost shows only results that your own server wrote.
- **Delivery path**: each server that moved the message, and how long each step took. A sender can write false steps, so Hyprpost marks the steps that your own server wrote.

## AI agents

Hyprpost has a built-in MCP server, so an AI agent on your computer (Claude Code, Codex, Cursor or another MCP client) can use your mail and calendar.

1. Open **Settings → AI** and turn on **Allow agents to connect**. It starts off.
2. Choose **Connect an agent**, then the agent (Claude Code, Codex or Other).
3. Choose its access in each account. Start with Read only: the agent's AI provider sees what the agent reads.
4. Choose **Make command**. For Claude Code and Codex, run the command once in a terminal. For another agent, choose **Show as MCP settings** and paste them in the agent's MCP settings (in most agents, a file named `mcp.json`). Hyprpost shows the key only once.

The agent can then search and read mail, read the text of text and PDF attachments, save attachments to `Downloads/Hyprpost`, organize threads, write drafts, and see and add events, as its access allows. For example: "Find this month's invoices and save the PDFs in a folder named Invoices." A saved file never replaces a file, and Hyprpost does not save files that run code (programs, scripts, installers).

Each agent's page shows its recent activity for 30 days, with **Undo**. **Make a new key** stops the old command, and **Remove agent** ends its access at once. Sending mail and answering or sending invitations are refused in this version: do them in Hyprpost. See [ADR 0023](adr/0023-mcp-server-and-agent-access.md).

## Move Hyprpost to another computer

Hyprpost puts what you choose into one file, and another Hyprpost takes it in.

1. On the old computer, open **Settings → Import and export**. Choose the parts: accounts, settings, and passwords and sign-ins.
2. A file with passwords and sign-ins always has a password. Write it down: Hyprpost cannot recover it.
3. Choose **Export…** and copy the file to the other computer.
4. On the other computer, choose **Import a Hyprpost file** on the first page, or **Settings → Import and export → Choose file…**.

You can import into a Hyprpost that is in use. It adds only what is missing: an account that is there keeps everything it has, and nothing is deleted. The same file twice changes nothing the second time.

- Your mail and events are not in the file: they sync again from your accounts.
- Google and Microsoft can ask you to sign in again on a new computer.

The file is an SQLite database with the `.hyperbox` extension, so other programs can read one with no password. See [ADR 0030](adr/0030-hyperbox-file.md).

## Sender photos

The thread list and message headers share one avatar cache in the mail profile at `cache/avatars/avatars.sqlite3`. Hyprpost checks the sender's address against local Evolution address books. Building with the `libebook-1.2` development files enables that source on Linux. Initials show while a lookup runs or when no photo is available.

In **Settings → General**, turn on **Company logos** to look up company domains, or **Gravatar photos** to look up a hash of the sender's address. Both switches start off. **Senders with no photo** chooses what shows when no source has a photo: initials (the default), or a picture that [DiceBear](https://www.dicebear.com) draws from a hash of the address, in one of seven styles. The hash is salted for each computer, so it differs from the one Gravatar gets. Builds read `HYPERBOX_LOGO_DEV_TOKEN` from the project-root `.env` file (or the build environment in CI). Only the Logo.dev publishable key (`pk_…`) goes into the executable. Users can turn on company logos without a key of their own. [Logos provided by Logo.dev](https://www.logo.dev).

## Desktop notifications

Hyprpost sends new-mail alerts to the desktop notification service: the freedesktop notification service on Linux, Notification Center on macOS, Windows notifications on Windows. The system controls their look, sound and Do Not Disturb. Use **Settings → Notifications** to choose which accounts can send alerts. On Linux, notifications need the desktop entry; on macOS, allow them at the first start; on Windows, they are in Settings › System › Notifications › Hyprpost. See [Install](install.md).

## Theme

**Settings → Appearance → Theme → System** follows your desktop: light or dark, and its accent color. On macOS and Windows, Hyprpost reads the system appearance and accent color. On Linux, it reads the XDG portal, KDE's `kdeglobals` and a [matugen](https://github.com/InioX/matugen) palette file; the template is in `crates/desktop/matugen/`. See [ADR 0005](adr/0005-system-theme-from-the-desktop.md).

**On Omarchy**, Hyprpost shows the colors of your Omarchy theme and changes with it. To choose another mode and theme only for Hyprpost, turn on **Settings → Appearance → Theme → Use a different theme**.

## The macOS menu bar

Click the menu bar item for the newest unread threads and the events that are left today. Click a row to open it in Hyprpost; **Join** shows for an event with a video link. The arrow keys and `Enter` choose, `N`, `M` and `C` start a new message, open the mail and open the calendar, and `Esc` closes the panel. Right-click the item for the menu with **Quit**.

An orange dot shows that new mail came since you last opened the panel. A filled envelope means that new mail waits in the inbox. See [ADR fork-0005](adr/fork-0005-menu-bar-panel.md).

## The Omarchy bar

On Omarchy, **Settings → General → Show in the Omarchy bar** puts a widget on the right side of the bar, and takes it off again. Move it with `omarchy bar move hyprpost.bar`, as every widget. While it is on the bar and Hyprpost runs, there is no tray icon.

- The icon changes color when new mail came since you last opened the popup. Paper in the box means that there is unread mail.
- Click the icon for the popup: the newest unread threads, and the events that are left today. After the last event of the day it shows the first one of tomorrow. Click a row to open it in Hyprpost. **Join** shows for an event with a video link.
- Middle-click the icon to open Hyprpost.
- In the popup, the arrow keys and `Enter` choose a row, `Shift+Enter` joins an event, and `N`, `M` and `C` start a new message, open the mail and open the calendar.

The popup speaks the language of Omarchy. After an update of Hyprpost, a changed widget shows from the next login. See [ADR fork-0003](adr/fork-0003-omarchy-bar-widget.md).
