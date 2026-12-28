# Texts that come from Rust

Status: built (2026-12-29). The `Rust` context in `crates/app/i18n/hyperbox_de.ts` holds the
texts that Rust code shows; `python3 tools/l10n.py check --lang de` reports 0 missing,
0 unfinished and 0 invalid. 469 Rust source texts are in the catalog.

## Mechanism: `tr` / `trn` at the app boundary

`crates/app/src/i18n.rs` exposes four functions on top of `QCoreApplication::translate` with the
context `Rust` (`crates/app/cpp/i18n.cpp`):

* `tr(source)` looks up `source`.
* `trn(source, n)` looks up the plural form for `n` and fills `%n` after the lookup.
* `tr_args(source, args)` translates `source`, then fills `%1`, `%2`, ... in one pass.
* `trn_args(source, n, args)` combines both.

The lookup uses the app language installed once before QML loads. It is safe from any thread
because translators are installed before workers start, and without a `QCoreApplication` (unit
tests) it returns the source text. Placeholders stay in the `.ts` file so German word order and
plural rules come from the translation; values are filled only after translation and are never
scanned for placeholders again. A missing or unknown text stays English.

Crates without Qt (`core`, `sync`, `backends`, `migrate`, `tokens`, booking clients, ...) do not
translate. Their finished English strings are translated where the app receives them in
`crates/app/src/external_texts.rs`:

* `text(source)` looks up the whole English string as a catalog entry, then recognizes the known
  formatted shapes (`offline: %1`, `server error: %1`, `"..." is not known. Use %2.`, ...) and
  recursively translates the inner text. Unknown text stays English.
* `error_text(error)` translates `Error::to_string()` through `text()`.
* `blocked(reason)` and `token_kind_label(kind)` map typed enums from crates without Qt.

The app's own visible strings call `tr`/`trn`/`tr_args`/`trn_args` directly at the place where
they are put into a QObject property or signal payload. Shared functions that agents and logs
also call keep their `Error` texts English; the UI passes them through `external_texts::error_text`
(or `text`) at its boundary. The German reply quote line is `Am %1 schrieb %2:` with a German
date (`Di., 10. Nov. 2026 um 09:41`); `plain.rs`, `agents/host.rs`, `mime/src/snippet.rs` and
`signature/src/sent.rs` recognize it. A German line counts as a quote header only when it has
an `@` in the line or a `>` line follows, so `Am Montag schrieb mir der Vermieter Folgendes:`
stays ordinary text; Hyperbox's own line always contains the sender's address. `Re:` and `Fwd:`
stay in the code; the forward header markers (`From:`, `Date:`, ...) stay English-source markers as
described below.

## How to add a text

1. For app code, call the narrow function at display time, for example
   `crate::i18n::tr("Inbox")`, `trn("%n invitations", n)`, or
   `tr_args("%1 stopped syncing", &[&name])`. Use `%1`, `%2`, ... for values and `%n` for the
   plural number; never pre-format the number or insert a value into the source string.
2. For a finished English string from a crate without Qt, add it to the catalog test in
   `external_texts.rs` (or add a shape in `text()` if it contains values) and call
   `crate::external_texts::text(...)` or `error_text(...)` at the app boundary.
3. Run `flock /tmp/hbx-ts.lock python3 tools/l10n.py update --lang de`. `lupdate` handles QML;
   the script scans `crates/app/src` for the four Rust calls and merges the `Rust` context
   without letting `lupdate` mark those messages vanished. Locations are not stored, so the
   output is stable across runs. It also resolves `tr(CONSTANT)` / `tr_args(CONSTANT)` uses of
   string constants and fails when the constant's text has no literal `tr("...")` entry in the
   catalog; add constants to the catalog test in `external_texts.rs` when they are passed to `tr`.
4. Translate the new entries, import them with `tools/l10n.py import` (or edit the `.ts` through
   the tool), and run `python3 tools/l10n.py check --lang de`. Follow `docs/l10n/de.md` (du,
   glossary, German quotes). Do not change the English source string.

`tools/test_l10n.py` covers Rust extraction, stable updates, vanished entries, constant catalog
checks, imports and `check` validation. `crates/app/tests/i18n.rs` installs German in its own
process and checks a German lookup, plural 1 and 5, a value filled after translation, an unknown
text staying English, a generated German quote line being recognized as a quote, and shared
agent/log error paths staying English. Unit tests in `plain.rs`, `agents/host.rs`,
`mime/src/snippet.rs`, `signature/src/sent.rs`, `mailbox.rs` and `view.rs` cover ordinary German
sentences, German quote recognition in snippets and signature learning, English server folder
names, and the `own` sender flag.

## What stays English and why

* **Keys, protocol values and sentinels.** Values compared in code or stored, such as the
  QML sentinel `"your terminal"` (`text_editor/command.rs`), the install label sentinel
  `"distribution package"` (translated only at the `Updates` boundary in `updates.rs`), account
  states (`"failed"`, `"retry"`), theme/import kinds, and `Re:`/`Fwd:` prefixes are never
  translated in Rust. The GitHub bug-report query values in `diagnostics.rs` (`AUR (hyperbox-bin)`,
  `Source build`, `source build` in log lines) and install labels are machine-facing data.
* **Forward headers inside the quoted original.** `From:`, `Date:`, `Subject:`, `To:`, `Cc:` and
  the `---------- Forwarded message ---------` separator stay English-source markers, like
  `Re:` and `Fwd:`; they are also recognized by the forward/reply parsing code.
* **Names and brands.** Editor and terminal program names (`Vi`, `VS Code`, `Kitty`, ...),
  meeting provider names (`Zoom`, `Microsoft Teams`, `Google Meet`, `Webex`, `Jitsi`) and link
  labels extracted from mail notes stay as written. `title`/`name`/`mimeType` and other JSON
  fields are data, not prose.
* **Logged or internal errors, and shared agent errors.** Strings only written to logs or debug
  output (for example `original_message.rs`'s `"Could not read the message."`,
  `thread_reader/parts.rs`, the `original::downloaded` server message, `signature_editor.rs`'s
  image-host key warning, and `component`/`Update` log lines) stay English; the UI shows its own
  translated text for those states. Errors returned by shared functions that agents or logs also
  see (`commands.rs`, `menu_actions.rs`, `calendar_week/mutations.rs`, `valid_guests`,
  `composer/drafts.rs` preparation, `agents.rs` window waits) stay English and are translated
  only at their UI boundary via `external_texts`. `Startup.detail` and `Updates.explanation` are
  supplied by packaging/configuration and shown verbatim. `UpdateStatus.qml`'s `git pull` is a
  copyable command.
* **Agent/MCP tool text.** `agents/host.rs`, `agents/settings.rs` and `agents/signature.rs`
  validation/error strings are returned to the AI tool as machine-readable instructions, not to
  the person; they stay English. The AI log lines that the person sees through QML are
  translated in `ai_run.rs` and `signature_editor.rs`.
* **Mail content and demo data.** Demo mails, account names, example addresses, generated
  filenames (`.eml`, `.zip`, custom folder names) and raw message content stay as they are.
  Built-in folder names and Gmail categories are translated in non-English apps where they are
  shown (`mailbox.rs`, `view.rs`, QML), while the raw folder name stays for queries; in English
  the server's own folder name (`Deleted Items`, `Junk E-mail`, ...) is kept exactly as before.
* **User-provided values.** Address names, folder names, subjects and server-returned details
  are inserted after translation and are never looked up as source texts.

## Findings about texts used as keys

* `theme`/`kind`/`state`/`reason` handoffs between Rust and QML are mostly short identifiers
  (`"failed"`, `"source"`, `"unreadable"`, `"your terminal"`); only their human-facing labels
  were translated. `OutboxReader.qml` used to display the Rust `reason` directly; the app now
  translates that finished error string at the `OutboxView` boundary while `failure_view` still
  classifies the raw English reason first.
* `HyperboxFile.failed` reasons, `InvitationView`'s `c.reason` and notification reasons were
  also finished English error strings crossing into QML; they now pass through
  `external_texts::text`/`error_text` at their boundary.
* `updates.rs` compares `p.label == "distribution package"` before translating the label, and
  `text_editor.rs`/QML compares the terminal sentinel `"your terminal"` before translating;
  neither comparison sees a translated string.
* Outlook/Gmail/Google account error paths in `core`/`sync` store English `Error` text; the app
  translates prefixes and known inner texts only at display. Account/sign-in secrets, settings
  keys and analytics event names were not wrapped in `tr`.
* German `On ... wrote:` recognition: both the English and German reply header are detected in
  plain-text quotes, folded quotes, list snippets and signature learning; the German date itself
  is generated by Rust in `compose.rs` and is never stored as a translated key. QML compares the
  boolean `MessageView.own` instead of the translated sender name, and folder titles/headers use
  the row's translated `label` while queries keep the raw `folder`.
