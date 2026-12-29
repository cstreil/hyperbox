<p align="center">
  <img src="docs/images/banner-dark.png#gh-dark-mode-only" alt="hyperbox. Hyper fast email client for the modern human, written in Rust. Free and open source. For Linux, macOS and Windows. Under it, the Hyperbox window: the sidebar with three accounts, the Unified Inbox and an open thread." width="880">
<img src="docs/images/banner-light.png#gh-light-mode-only" alt="hyperbox. Hyper fast email client for the modern human, written in Rust. Free and open source. For Linux, macOS and Windows. Under it, the Hyperbox window: the sidebar with three accounts, the Unified Inbox and an open thread." width="880">
</p>

> **This is an opinionated personal fork of Hyperbox by Hossam Saraya**, with changes mostly in UI and design. For the official app, its downloads, community and donations, go to the [original project](https://github.com/daedlock/hyperbox) or [hyperbox.email](https://hyperbox.email).

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-5a49f0?style=flat-square" alt="License: GPL-3.0-or-later"></a>
  <img src="https://img.shields.io/badge/platform-Linux%20%C2%B7%20macOS-5a49f0?style=flat-square" alt="Platform: Linux and macOS">
  <img src="https://img.shields.io/badge/Rust-2024-5a49f0?style=flat-square&logo=rust&logoColor=white" alt="Rust 2024 edition">
  <img src="https://img.shields.io/badge/Qt-6%20%C2%B7%20QML-5a49f0?style=flat-square&logo=qt&logoColor=white" alt="Qt 6 and QML">
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#what-this-fork-changes">Fork changes</a> ·
  <a href="#features">Features</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#how-hyperbox-compares">Compare</a> ·
  <a href="#documentation">Docs</a> ·
  <a href="#support-the-original-hyperbox">Support the original</a> ·
  <a href="https://github.com/daedlock/hyperbox">Original project</a>
</p>

<br>

<img src="docs/images/dark-film.webp#gh-dark-mode-only" alt="The first start of Hyperbox: Add your first account, the address, the provider found, the app password, the checks, Getting your mail, and the Unified Inbox with three accounts.">
<img src="docs/images/light-film.webp#gh-light-mode-only" alt="The first start of Hyperbox: Add your first account, the address, the provider found, the app password, the checks, Getting your mail, and the Unified Inbox with three accounts.">

<p align="center"><a href="https://hyperbox.email/">Hyperbox</a> is an email client for <a href="https://hyperbox.email/email-client-for-linux">Linux</a>, <a href="https://hyperbox.email/email-client-for-mac">macOS</a> and <a href="https://hyperbox.email/email-client-for-windows">Windows</a>.<br>Every account in one calm window. A calendar and booking links beside your mail.<br>Your mail stays on your computer.</p>

<table align="center">
  <tr>
    <td align="center" width="240"><a href="docs/bench/README.md"><b>17 ms</b></a><br><sub>from a click to an open mail</sub></td>
    <td align="center" width="240"><a href="docs/adr/0022-mail-pages-drawn-by-the-app.md"><b>No browser inside</b></a><br><sub>HTML mail drawn on the GPU</sub></td>
    <td align="center" width="240"><b>Offline</b><br><sub>read, write and search on a train</sub></td>
  </tr>
</table>

## What this fork changes

- **A calmer mail and calendar view.** In wide windows with the sidebar open, one navigation column holds a Mail | Calendar switch. Thread rows have two lines, the reader has no cards, and secondary text stays at 4.5:1 contrast or more.
- **Choice after archive, delete or move.** You choose whether the next thread opens or nothing opens.
- **Folders show as a tree.** A folder without a role shows its full path (`Work/Clients`), on IMAP and JMAP too, and each level opens and closes in the sidebar. Drag a thread to a folder in the sidebar to move it there.
- **On Omarchy, Hyperbox follows your Omarchy theme.** It shows the theme's own colors and changes with it. A switch in Settings › Appearance gives you Hyperbox's modes and themes back. Other desktops do not change.
- **Hyperbox sits in the Omarchy bar, if you want.** A switch in Settings › General puts a widget on the bar. Its icon changes color when new mail came since you last looked, and its popup shows your unread mail and what is left of today. You can move it to any place on the bar.
- **Mailflare works over JMAP.** Mailflare IDs with `~` work, and each address maps to a mailbox over its folders. Sender and subject come from the parsed message, since Mailflare sends no headers, and mail to Bcc recipients is delivered too. Since Mailflare 0.5.8 its web UI has labels, not folders: mail moved to a folder over JMAP shows nowhere in the web UI, and a label set there does not show over JMAP.
- **Usage data is off by default.** Nothing is recorded or sent until you turn it on.
- **Google accounts use an app password; no new Microsoft accounts for now.** Google sign-in in the browser is not part of this fork, so every Google entry (the chooser, a typed Gmail address, a Google account from another mail app) opens the app password page: IMAP and SMTP with a 16-letter app password. An app password needs 2-Step Verification on the Google account; accounts in Advanced Protection or with an admin that blocks app passwords cannot make one. Google Calendar needs your own Google app and is optional; mail works without it. Microsoft accounts are not offered for new accounts, and accounts that already exist in Hyperbox keep working. Other accounts use IMAP, SMTP or JMAP with a password, including a JMAP server typed by hand in account setup.

## Install

This fork provides release builds for Linux x86_64, Linux aarch64 and macOS on Apple silicon (M1 and later). Download them from the [releases page of this fork](https://github.com/cstreil/hyperbox/releases). Those releases update themselves from this fork's GitHub releases.

On Linux and macOS, the recommended way is the fork's install script:

```sh
curl -fsSL https://github.com/cstreil/hyperbox/releases/latest/download/install.sh | sh
```

On Linux it installs the AppImage for your architecture (`x86_64`, or `aarch64` on ARM) as `~/Applications/Hyperbox.AppImage`, also on Arch and Omarchy. The x86_64 AppImage needs glibc 2.35 (Ubuntu 22.04, Debian 12, Fedora 36 and later); the aarch64 AppImage needs glibc 2.39 (Ubuntu 24.04, Debian 13, Fedora 40 and later). On macOS it installs the arm64 DMG's app. The [install guide](docs/install.md) has the details and the macOS first-open note.

The original project's downloads (the AUR package, the Nix flake, the Windows installer and `hyperbox.email`) install the original Hyperbox, not this fork. The fork's own source is in this repository.

<details>
<summary><b>Build from source</b></summary>
<br>

Rust 1.89 or later, Qt 6 (Quick, Multimedia), clang and [sccache](https://github.com/mozilla/sccache). On Arch Linux:

```sh
sudo pacman -S --needed base-devel git clang rustup sqlite \
    qt6-base qt6-declarative qt6-shadertools qt6-svg qt6-multimedia
rustup default stable && cargo install sccache --locked
git clone https://github.com/cstreil/hyperbox.git && cd hyperbox
cargo run --release -- --demo     # demo accounts first
```

More: [install guide](docs/install.md) · [dev setup](CONTRIBUTING.md)

</details>

## Features

<table>
  <tr>
    <td width="50%" valign="top"><b>One inbox for every account</b><br>Gmail, Outlook, Fastmail, iCloud, Proton and any IMAP or JMAP server, each with its own color.</td>
    <td width="50%" valign="top"><b>Local-first</b><br>Every action changes your computer first and the server after. Press <kbd>Z</kbd> to undo.</td>
  </tr>
  <tr>
    <td valign="top"><b>Search as you type</b><br>Full-text search over all your mail, on your computer, with each key.</td>
    <td valign="top"><b>Calendar and booking links</b><br>Google, Microsoft 365 and CalDAV calendars, and one link where people book your free time.</td>
  </tr>
  <tr>
    <td valign="top"><b>AI agents, on your terms</b><br>A built-in MCP server for Claude Code, Codex and Cursor, with access per account and Undo. <a href="docs/guide.md#ai-agents">Connect an agent</a></td>
    <td valign="top"><b>Private by design</b><br>No scripts in mail, remote images blocked until you allow them, tokens in the system keyring.</td>
  </tr>
  <tr>
    <td valign="top"><b>At home on your desktop</b><br>Your desktop's accent color, light and dark mode, 11 themes, native Wayland, a tray icon on Linux and Windows, a menu bar item on macOS.</td>
    <td valign="top"><b>Every action has a key</b><br><kbd>Ctrl</kbd>+<kbd>K</kbd> opens the command palette, and <kbd>?</kbd> shows every shortcut.</td>
  </tr>
</table>

## Screenshots

The banner, the film and the screenshots below show the original Hyperbox design. This fork changes the look of the mail and calendar view.

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/dark-calendar.png#gh-dark-mode-only" alt="The calendar week view with events from three accounts.">
<img src="docs/images/light-calendar.png#gh-light-mode-only" alt="The calendar week view with events from three accounts.">
      <p align="center"><b>Calendar.</b> Every account's calendars in one week.</p>
    </td>
    <td width="50%">
      <img src="docs/images/dark-booking.png#gh-dark-mode-only" alt="Booking settings: the booking link, three event types and the hours.">
<img src="docs/images/light-booking.png#gh-light-mode-only" alt="Booking settings: the booking link, three event types and the hours.">
      <p align="center"><b>Booking.</b> Your link, your event types, your hours.</p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/dark-palette.png#gh-dark-mode-only" alt="The command palette over an open thread, with Reply, Archive and Move to folder.">
<img src="docs/images/light-palette.png#gh-light-mode-only" alt="The command palette over an open thread, with Reply, Archive and Move to folder.">
      <p align="center"><b>Command palette.</b> Every action, one key away.</p>
    </td>
    <td width="50%">
      <img src="docs/images/dark-settings.png#gh-dark-mode-only" alt="Appearance settings: mode, layout, motion and the themes.">
<img src="docs/images/light-settings.png#gh-light-mode-only" alt="Appearance settings: mode, layout, motion and the themes.">
      <p align="center"><b>Appearance.</b> Your desktop's colors or one of 11 themes, in three layouts.</p>
    </td>
  </tr>
</table>

## How Hyperbox compares

Hyperbox lays HTML mail out with [litehtml](https://github.com/litehtml/litehtml) and draws it on the GPU itself, without a browser. For the comparison table with other mail apps, see the [original project's README](https://github.com/daedlock/hyperbox#how-hyperbox-compares).

## More

<details>
<summary><b>Accounts and providers</b></summary>
<br>

| Provider | Sign-in | Mail | Calendar |
| --- | --- | --- | --- |
| Gmail and Google Workspace | App password for this fork | IMAP, SMTP | Google Calendar with your own Google app |
| Outlook.com and Microsoft 365 | Microsoft sign-in | IMAP, SMTP or Microsoft Graph | Microsoft Graph |
| Fastmail | Fastmail sign-in, or app password | JMAP with push; IMAP and SMTP with an app password | CalDAV |
| iCloud | App password | IMAP, SMTP | CalDAV |
| Yahoo, AOL, Zoho, GMX, WEB.DE, Yandex | App password | IMAP, SMTP | CalDAV |
| Proton Mail | [Proton Mail Bridge](https://proton.me/mail/bridge) password | IMAP, SMTP through Bridge | — |
| A JMAP server, such as Stalwart | Password | JMAP, found from your address or typed, with push | CalDAV, with push when it is on the same server |
| Any other server | Password | IMAP, SMTP, found from your address | CalDAV, when the server publishes it |

This fork offers no new Microsoft accounts for now: a Microsoft address typed in account setup is refused. Google accounts connect with an app password over IMAP and SMTP; Google sign-in in the browser is not part of this fork. An app password needs 2-Step Verification on the Google account; accounts in Advanced Protection or with an admin that blocks app passwords cannot make one. Accounts that already exist in Hyperbox keep working. Other accounts use IMAP, SMTP or JMAP with a password.

Type your address, and Hyperbox finds the servers. For a custom domain, it reads the domain's mail records. When a server offers JMAP (`/.well-known/jmap` or a `_jmap._tcp` record), Hyperbox uses it in place of IMAP and SMTP: one connection reads, sends and pushes new mail and calendar changes, so nothing polls.

</details>

<details>
<summary><b>Keyboard shortcuts</b></summary>
<br>

| Navigate | | Act | | Write | |
| --- | --- | --- | --- | --- | --- |
| Next / previous | <kbd>J</kbd> <kbd>K</kbd> | Archive | <kbd>E</kbd> | Compose | <kbd>C</kbd> |
| Open / back | <kbd>Enter</kbd> <kbd>Esc</kbd> | Move to folder | <kbd>V</kbd> | Reply | <kbd>R</kbd> |
| Search | <kbd>/</kbd> | Star | <kbd>S</kbd> | Reply all | <kbd>Shift</kbd> <kbd>R</kbd> |
| Command palette | <kbd>Ctrl</kbd> <kbd>K</kbd> | Read or unread | <kbd>U</kbd> | Forward | <kbd>F</kbd> |
| Go to account 1–9 | <kbd>G</kbd> <kbd>1</kbd>–<kbd>9</kbd> | Delete | <kbd>#</kbd> | Send | <kbd>Ctrl</kbd> <kbd>Enter</kbd> |
| Mail / calendar | <kbd>G</kbd> <kbd>M</kbd> · <kbd>G</kbd> <kbd>C</kbd> | Undo | <kbd>Z</kbd> | Settings | <kbd>Ctrl</kbd> <kbd>,</kbd> |

Press <kbd>?</kbd> in the app to see every shortcut. Settings › Keyboard changes them: choose the Superhuman, the Gmail or the Thunderbird preset, or add keys of your own.

</details>

<a name="usage-data"></a>
<details>
<summary><b>Usage data: what Hyperbox sends</b></summary>
<br>

Hyperbox sends no usage data unless you turn it on. Anonymous usage data shows which features people use and what breaks. Never your mail.

**Turn it on or off:** Settings › General › Send anonymous usage data. With `DO_NOT_TRACK=1` or `HYPERBOX_NO_ANALYTICS=1`, the switch stays off. Debug builds and `--demo` send nothing.

**When it is on, it sends:**
- the app version, the system (OS, version, architecture, desktop, screen scale, GPU maker);
- a random install ID, linked to no account;
- your country (the server drops your IP address);
- the type of each account (Gmail, Microsoft, IMAP), never its address;
- feature use, as counts per day;
- memory use (one rounded number a day);
- which AI agent tools are called and whether Hyperbox allowed them, never what they read or wrote;
- start and sync times, crashes, hangs and error types, with code addresses, never memory contents or error text.

**It never sends:** addresses, names, subjects, mail text, search words, folder names, events, file names or URLs.

Every event is a typed value in the code, and the server drops any field it does not know. The full list: [ADR 0026](docs/adr/0026-usage-analytics.md).

</details>

## Documentation

| Document | Content |
| --- | --- |
| [Questions and answers](https://hyperbox.email/faq) | Providers, privacy, platforms and price (the original project's site). |
| [User guide](docs/guide.md) | Google Calendar, AI agents (MCP), sender photos, notifications, the system theme. |
| [Install](docs/install.md) | The release downloads of this fork, the keyring, and a source install. |
| [Release](docs/release.md) | How a release of this fork is built and published. |
| [Report a bug](docs/bug-report.md) | What to put in a bug report for this fork, where the log and crash files are, and what to remove first. |
| [Security](SECURITY.md) | How to report a vulnerability in private, and what is in scope. |
| [Contributing](CONTRIBUTING.md) | The crates, the dev tools, and the rules for a good change. |
| [Decisions](docs/adr/) | Architecture decision records. |
| [Glossary](CONTEXT.md) | The words Hyperbox uses in code and UI. |
| [Agent rules](CLAUDE.md) | The rules for Claude Code agents, and [lessons by area](docs/agents/). |

## Google security audit (CASA)

To let people sign in to Gmail with Google, an app that reads mail must pass Google's verification, and that includes an independent security audit: [CASA](https://appdefensealliance.dev/casa) (Cloud Application Security Assessment). Until it passes, Google limits the app to 100 people.

The original author, Hossam Saraya, paid for the audit with his own money. An authorized lab tests the source code of the original Hyperbox against the CASA requirements, and Google then reviews its report. The audit is in progress now. This fork does not use the Hyperbox Google client: Google accounts connect with an app password over IMAP and SMTP. An app password needs 2-Step Verification on the Google account; accounts in Advanced Protection or with an admin that blocks app passwords cannot make one. Microsoft accounts are not offered for new accounts. Accounts that already exist in Hyperbox keep working.

## Support the original Hyperbox

Hyperbox is free and open source, and it always will be. Hossam Saraya builds the original Hyperbox alone, with no investors and no ads. This fork takes no donations. If the original Hyperbox makes your mail a little better, a donation gives its author more time to work on it: new features, faster fixes, and the costs of keeping it running. Every donation helps, big or small. Thank you!

<a href="https://paypal.me/hossamsaraya"><img src="https://img.shields.io/badge/Donate%20with%20PayPal-5a49f0?style=for-the-badge&logo=paypal&logoColor=white" alt="Donate to the original author with PayPal" height="40"></a>

## Contributors

A lot of what works in Hyperbox works because someone here fixed it. They got stuck IMAP and Outlook accounts syncing again, made the trackpad scroll right on macOS, and made attachments open on Windows. Save as PDF came from them too. Thank you, all of you!

<a href="https://github.com/daedlock/hyperbox/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=daedlock/hyperbox" alt="Photos of the people who contributed to Hyperbox">
</a>

## Community and support

- **Talk:** [Discord](https://discord.gg/SWndJDP7tn) · [Discussions](https://github.com/daedlock/hyperbox/discussions) (the original project's community, for the original Hyperbox)
- **Report a bug:** [what to send](docs/bug-report.md); report problems of this fork in [this fork's issues](https://github.com/cstreil/hyperbox/issues)
- **Contribute:** [CONTRIBUTING.md](CONTRIBUTING.md)
- **How it is made:** by one developer with Claude Code agents, from written rules ([CLAUDE.md](CLAUDE.md)) and [decision records](docs/adr/)

## License

Hyperbox is free software under the [GNU General Public License v3.0 or later](LICENSE).

The interface uses [Geist and Geist Mono](https://github.com/vercel/geist-font), and the logo uses [Space Grotesk](https://github.com/floriankarsten/space-grotesk), all under the SIL Open Font License 1.1. Company logos are [provided by Logo.dev](https://www.logo.dev).

<br>

<p align="center">
  <img src="crates/desktop/data/icons/hicolor/64x64/apps/email.hyperbox.Hyperbox.png" width="32" height="32" alt="">
</p>
