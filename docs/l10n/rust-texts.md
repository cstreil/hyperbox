# Texts that come from Rust

Status: inventory for the localization follow-up (2026-12-28). Nothing here is translated in Rust yet.

## Why "Synced just now" stayed English in pseudo

The mail footer status is produced in Rust: `status_text()` in
`crates/app/src/mail_service/account_state.rs:136-150` returns `"Sign-in needed"`, `"Offline"`,
`"Sync failed"`, `"Waiting for the server"`, `"Syncing…"` and `"Synced just now"`. `MailStatus.qml`
used `MailService.status` directly when the scope is the Unified view (`scopeState === null`). The
per-account branch already wrapped the same states in `qsTr`, but the All-accounts branch did not.
That is fixed now in `crates/app/qml/MailStatus.qml`: `statusText()` maps the six Rust strings
through `qsTr()` before display; the English text is unchanged. Other QML literal searches found no
other visible unwrapped UI string in `crates/app/qml` or `crates/ui/qml` (the one literal left is the
technical `git pull` command in `UpdateStatus.qml`, which is a command to copy, not prose).

The same category is wider: many status, notice, error, permission, update and notification texts
are built in Rust and reach the main windows through QML properties. They cannot be translated by
QLabel/QML `qsTr()`, because the lookup happens in Rust long before the QML text is shown. The list
below is the inventory for the main daily-use windows (mail list/reader, composer, calendar,
booking, settings, tray, OS notifications). Strings from test modules, log messages, demo fixtures
and HTML templates were left out; count is the number of candidate UI strings in the cleaned set
(266 extracted entries plus the manually listed core status/notification entries below).

## Proposed mechanism (not built yet): one `tr` at the app boundary

Add one small translation function in the app boundary and keep the `.ts` file as the single
catalog:

```cpp
// crates/app/cpp/i18n.cpp / i18n.h
QString hyperbox_app_tr(const QString &context, const QString &source, int n = -1)
{
    return QCoreApplication::translate(context.toUtf8().constData(),
                                       source.toUtf8().constData(), nullptr, n);
}
```

Expose it through the existing `cxx_qt` bridge (`crates/app/src/i18n.rs`) as `crate::i18n::tr(context,
source)` / `trn(context, source, n)` and in Rust use a small macro at display time:

```rust
pub fn tr(source: &str) -> QString { crate::i18n::translate("Rust", source, -1) }
// tr!("Hyperbox could not save the account photo.")
```

* Do not cache translated strings: the language is installed once before the QML engine starts, and
  a restart is required, so every call may simply look up the active `QTranslator`.
* Call `tr()` where the text is put on a QObject property or signal payload (for example
  `status`, `accountsJson` reason/help, `notice`, `eventCreated` error, notification title/body).
  Format strings are translated *before* their arguments are filled (`tr("%1 is busy.").arg(name)`),
  so `%1`/`%n` and plural rules stay in the `.ts` file.
* `tools/l10n.py update` has to extract Rust as well as QML: scan `crates/app/src` (and the shared
  crates that emit user texts) for `tr!`, `tr(`, `trn(` and the existing string constants returned
  from wrapper functions, add them under a dedicated `Rust` context in the same
  `hyperbox_<lang>.ts` (no change to `export`/`import`: the JSON already carries context, file,
  line and duplicates). `check` validates them with the same placeholder/HTML/ellipsis rules.
* QML keeps using `qsTr()` for its own text. If a Rust value is mapped by QML today (for example
  `MailStatus.qml`), either map it with `tr()` at the boundary or keep one explicit mapping table;
  prefer `tr()` at the boundary so the translator sees one source per text.

A bulk replacement should be done in a separate change, starting with the footer/banner texts and
the notification strings, because `format!` calls around them construct sentences from pieces too.

## Core mail status and banner texts

| File:line | Text (count) |
| --- | --- |
| `crates/app/src/mail_service/account_state.rs:139` | `Sign-in needed` (1) |
| `crates/app/src/mail_service/account_state.rs:141` | `Offline` (1) |
| `crates/app/src/mail_service/account_state.rs:143` | `Sync failed` (1) |
| `crates/app/src/mail_service/account_state.rs:145` | `Waiting for the server` (1) |
| `crates/app/src/mail_service/account_state.rs:147` | `Syncing…` (1) |
| `crates/app/src/mail_service/account_state.rs:149` | `Synced just now` (1) |
| `crates/app/src/mail_service/account_state.rs:262` | `{name} stopped syncing: Bridge has a new certificate.` (1) |
| `crates/app/src/mail_service/account_state.rs:272` | `{name} mail is paused. Hyperbox needs your approval or your admin’s.` (1) |
| `crates/app/src/mail_service/account_state.rs:283` | `{name} asked Hyperbox to wait.` (1) |
| `crates/app/src/mail_service/account_state.rs:287` | `{name} is busy.` (1) |
| `crates/app/src/mail_service/account_state.rs:291` | `Offline. Changes will sync when you reconnect.` (1) |
| `crates/app/src/mail_service/account_state.rs:303` | `Sign in to {name} again.` (1) |
| `crates/app/src/mail_service/account_state.rs:298` | `{name} stopped syncing. IMAP may be off in Outlook settings.` (1) |
| `crates/app/src/mail_service/account_state.rs:301` | `{name} stopped syncing. Your plan may not allow mail apps.` (1) |
| `crates/app/src/mail_service/account_state.rs:307` | `{name} could not sync.` (1) |
| `crates/app/src/mail_service/account_state.rs:308` | `Blocked` reason `to_string()` (1) |
| `crates/app/src/mail_service.rs:435` | `Could not apply a change: {error}` (1) |
| `crates/app/src/mail_service.rs:613` | `Moved to {name}` (1) |
| `crates/app/src/mail_service.rs:651` | `Marked as unread from here` (1) |
| `crates/app/src/mail_service.rs:770` | `Hyperbox found no photo for this address. Choose an image from your computer.` (1) |
| `crates/app/src/mail_service.rs:864` | `Could not read the signature.` (1) |
| `crates/app/src/mail_service.rs:901` | `This sync window is not valid.` (1) |
| `crates/app/src/menu_actions.rs:121,133,138,144` | `This message is no longer in this thread.`, `This thread is no longer available.`, `This account is no longer available.`, `Choose a folder in this account.` (4) |
| `crates/app/src/commands.rs:142` | `This thread is gone.` (1) |
| `crates/app/src/thread_list_model/paging.rs:41,54` | `The account does not sync.`, `The server returned the same folder page twice.` (2) |
| `crates/app/src/original_message.rs:166` | `Could not read the message.` (1) |

## Area inventory (file:line and count)

The table lists every source file in the cleaned inventory; the detailed strings for the error,
action and notification paths follow the table and in the counts above.

| Area | File | Count | Lines |
| --- | --- | ---: | --- |
| Mail / shell | `crates/app/src/mail_service/account_state.rs` | 16 | 136-150, 262-316 |
| Mail / shell | `crates/app/src/mail_service.rs` | 6 | 435, 613, 651, 770, 864, 901 |
| Mail / shell | `crates/app/src/mail_service/sign_in.rs` | 2 | 78-79, 136-140 (Google/Microsoft browser/waiting hand-off) |
| Mail / shell | `crates/app/src/commands.rs` | 1 | 142 |
| Mail / shell | `crates/app/src/menu_actions.rs` | 4 | 121, 133, 138, 144 |
| Mail / shell | `crates/app/src/thread_list_model/paging.rs` | 2 | 41, 54 |
| Mail / shell | `crates/app/src/thread_reader.rs` / `original_message.rs` | 1 | `Could not read the message.` at `original_message.rs:166` |
| Reader | `crates/app/src/original_message.rs` | 1 | 166 |
| Composer | `crates/app/src/compose.rs` | 11 | 366-391, 629, 775-784 (quote/forward headers; `Re:`/`Fwd:` stay) |
| Composer | `crates/app/src/composer.rs` | 13 | 428, 581-582, 715, 869-878, 1019-1047 |
| Composer | `crates/app/src/composer/drafts.rs` | 17 | 51-54, 118, 159, 235, 260-265, 311-401, 422-470 |
| Composer | `crates/app/src/composer/draft_files.rs` | 8 | 18, 109, 132, 233, 250, 287, 329 |
| Composer | `crates/app/src/composer/original.rs` | 3 | 106, 129, 134 |
| Composer | `crates/app/src/composer/original_files.rs` | 9 | 51-71, 124, 143 |
| Composer | `crates/app/src/compose/checks.rs` | 9 | 172-205 |
| Composer | `crates/app/src/compose/sender.rs` | 8 | 217, 231, 255, 291, 294 |
| Composer | `crates/app/src/attachment_files.rs` | 8 | 247, 1055-1057, 1062-1069 |
| Accounts / sign-in | `crates/app/src/service/sign_in.rs` | 15 | 278-337, 401, 423, 430, 574 |
| Accounts / sign-in | `crates/app/src/service/microsoft.rs` | 3 | 31-32, 119 |
| Accounts / sign-in | `crates/app/src/service/gmail.rs` | 2 | 28-30 (`BROWSER_TEXT`, `WAITING_TEXT`) |
| Accounts / sign-in | `crates/app/src/service.rs` | 22 | 572-831 (removed account, name/color/icon, photo/Gravatar, folder) |
| Accounts / sign-in | `crates/app/src/service/caldav.rs` | 6 | 46-93 |
| Accounts / sign-in | `crates/app/src/account_avatar.rs` | 10 | 109-200 |
| Accounts / sign-in | `crates/app/src/account_order.rs` | 6 | 51-84 |
| Accounts / sign-in | `crates/app/src/agent_settings.rs` | 1 | 266 |
| Calendar | `crates/app/src/calendar_week.rs` | 12 | 305, 322, 324, 337, 345, 350, 385, 390, 398, 629, 753, 1242 |
| Calendar | `crates/app/src/service/calendar.rs` | 16 | 57-421 |
| Calendar | `crates/app/src/calendar_week/mutations.rs` | 12 | 36-439 |
| Calendar | `crates/app/src/calendar_week/conflict.rs` | 9 | 127-341 |
| Calendar | `crates/app/src/calendar_week/invitation.rs` | 3 | 56, 62, 217 (provider names and extracted link labels) |
| Booking | `crates/app/src/service/booking/access.rs` | 12 | 74-287 |
| Booking | `crates/app/src/service/booking/setup.rs` | 3 | 34, 141, 170 |
| Booking | `crates/app/src/booking.rs` | 4 | 286, 290, 367, 374 |
| Settings / appearance | `crates/app/src/themes.rs` | 8 | 117-373 |
| Settings / appearance | `crates/app/src/text_editor/command.rs` | 8 | 56-91 (editor names; `your terminal` is a label) |
| Settings / update | `crates/app/src/install.rs` | 2 | 80, 91 (`distribution package`); marker explanation is external packager text |
| Settings / update | `crates/app/src/diagnostics.rs` | 3 | 71, 90, 97 (`source build`, `AUR (hyperbox-bin)`, `Source build`) |
| Signature / AI | `crates/app/src/signature_editor.rs` | 6 | 424, 437, 1140, 1333, 1338, 1541 |
| Signature / AI | `crates/app/src/ai_run.rs` | 4 | 206, 234, 283, 292 |
| Signature / AI | `crates/app/src/agents.rs` | 2 | 168, 177 |
| OS notifications | `crates/app/src/notifications.rs` | 2 | 126 (`Hyperbox test`, `Desktop notifications work.`) |
| OS notifications | `crates/app/src/notifications/delivery.rs` | 21 | 178-191, 454-455, 475-481, 524-550, 1078-1079 |
| OS notifications | `crates/app/src/notifications/calendar_watch.rs` | 21 | 103, 264-266, 302-307, 328, 371-389, 394, 313-357 |
| OS notifications | `crates/app/src/notifications/reminders.rs` | 16 | 149-161, 183-198 |
| OS notifications | `crates/app/src/notifications/booking_notice.rs` | 8 | 16-17, 23, 25-29, 48 |
| Tray / menu bar | `Main.qml` | 0 Rust strings | Tray state/tooltip/menu strings are already `qsTr` in `Main.qml:441-448, 1561`; Rust `Tray` C++ takes them as arguments. |

## Visible notification strings (the highest-priority Rust set)

* New mail (`notifications/delivery.rs:178-191, 454-455, 475-481, 524-550, 1078-1079`):
  `1 new message from a person`, `1 new message`, `While you were offline.`, `No subject`,
  `(1 other new message)`, `({others} other new messages)`, `No reply to “{}”`,
  `The thread is at the top of the Inbox again.`, `Gmail asks to sign in again`,
  `Google asks every 7 days while Hyperbox is in testing.`, `Sign in again to get new mail.`,
  `“{subject}” needs attention`, `“{subject}” was not sent`, `Your answer to “{title}” was not sent`,
  `Hyperbox is still running`, `It keeps getting mail and sending from the Outbox. Quit from the menu to stop it.`
* Calendar watch (`notifications/calendar_watch.rs:103, 264-266, 302-307, 313-357, 371-394`):
  `The organizer`, `{who} invited you · {span}`, `Same time as “{other}”`, `It was at {}.`,
  `It was on {}.`, `{who} moved it to {}.`, `{who} removed the place.`, `{who} changed the place to {}.`,
  `{who} changed the video link.`, `{who} cancelled {when}.`, `{who} cancelled {when}. The other dates stay.`,
  `{title} cancelled`, `1 invitation`, `{n} invitations`, `{n} changed`, `{n} cancelled`,
  `While you were away: {body}`, `{n} calendar updates`, `Untitled event`.
* Reminders (`notifications/reminders.rs:149-161, 183-198`): `Today`, `In 1 minute`,
  `In {n} minutes`, `Now`, `Started 1 minute ago`, `Started {n} minutes ago`, `Started 1 hour ago`,
  `Started {n} hours ago`, `today`, `and {n} more`, `{n} events started`, `Untitled event`.
* Booking notices (`notifications/booking_notice.rs:16-48`): `Booking cannot reach your calendar`,
  `Sign in again in Settings › Booking.`, `a meeting`, `{who} booked {what}`,
  `{who} asks to book {what}`, `{who} moved {what}`, `{who} canceled {what}`, `To {when}`.
* Test notification (`notifications.rs:126`): `Hyperbox test`, `Desktop notifications work.`.

## Other visible Rust sets (file summaries)

* Account/sign-in errors (`service/sign_in.rs:278-337`, `service/microsoft.rs:31-32,119`,
  `service/gmail.rs:28-30`, `service.rs:572-831`, `service/caldav.rs:46-93`,
  `account_avatar.rs:109-200`, `account_order.rs:51-84`): statuses for removed accounts, wrong
  Google/Microsoft account, offline, keyring/file permission, Fastmail plan/device, avatar and
  Gravatar, photo/icon/name/color validation, archive folder gone. `Sign-in cancelled.` etc.
* Composer/draft errors (`composer.rs`, `composer/drafts.rs`, `composer/draft_files.rs`,
  `composer/original*.rs`, `compose/checks.rs`, `compose/sender.rs`, `attachment_files.rs`):
  missing recipient/invalid address, unsent draft, sending/uploaded, missing original, attachment
  save errors, checks (`This message has no subject.`, placeholder/file/Bcc warnings), signature
  address errors.
* Calendar errors/conflicts (`calendar_week.rs:305-398,629,753,1242`,
  `service/calendar.rs:57-421`, `calendar_week/mutations.rs:36-439`,
  `calendar_week/conflict.rs:127-341`): permission, offline, refresh, invalid event, stale event,
  invite conflicts, guest changes, provider names.
* Booking (`service/booking/access.rs:74-287`, `service/booking/setup.rs:34-170`,
  `booking.rs:286-374`): keyring, Google permission, calendar unavailable, invalid link name,
  setup first, unknown booking call, save file.
* Settings/updates/appearance (`themes.rs:117-373`, `text_editor/command.rs:56-91`,
  `diagnostics.rs:71-97`, `install.rs:80,91`): theme gone/larger than 64 KB/not a theme,
  pasted/custom theme labels, editor names, install labels, packager explanation
  (`Updates.explanation` is supplied by the package marker and shown verbatim in
  `UpdateStatus.qml`).
* AI/signature (`signature_editor.rs:424-1541`, `ai_run.rs:206-292`, `agents.rs:168,177`):
  signature too large/unreadable/logo upload, AI busy/not installed/run folder, window not ready.
* Quoted/forwarded headers (`compose.rs:629,775-784`): `On {}, {} wrote:` is deliberately left for
  later (owner decision); `Re:`/`Fwd:` stay; `From:`/`Date:`/`Subject:`/`To:`/`Cc:` and the
  forwarded separator are English-source markers that need the same decision later.

## QML texts that were only unwrapped

* Fixed now: `MailStatus.qml` (`statusText()` maps the six `MailService.status` values through
  `qsTr`; the All-accounts footer no longer bypasses `qsTr`).
* `UpdateStatus.qml:249` `"git pull"` is a command shown in a copyable command field, not prose.
* Everything else visible in the main QML files goes through `qsTr`; any remaining English in the
  main windows comes from Rust properties/signals listed above (account state `reason`/`help`,
  `weekModel.error`, `eventCreated` error, `BookingShareTimes.failed`, `Updates.explanation`,
  `Startup.detail`, notification titles/bodies).
