# fork-0001: Localization

Date: 2026-12-28. Status: accepted (owner).

## Decision
Hyperbox has a multilingual UI. English stays the source language: every source string is
written in `qsTr()` in the QML, and upstream English text is never changed for a translation.
Translations live in `crates/app/i18n/hyperbox_<lang>.ts` (Qt Linguist source, one file per
language). `lrelease` compiles each `.ts` to a `.qm` at build time, and the build embeds the
`.qm` files and Qt's own `qtbase_<lang>.qm` (when the Qt installation has it) under `:/i18n/`.
The macOS bundle, the AppImage and a source build need no separate translation files. A tree
with no `.ts` files (upstream) builds in English without Qt's Linguist tools; every build path
of this fork has `lrelease` or fails with a clear message.

The app language is **System** (default), **English** or **Deutsch** in Settings › General,
stored as `appearance/language` in the settings file, in the Hyperbox file settings list and
the MCP settings. An unknown stored value means System; a system language without a
translation means English; a missing text shows its English source. Language names stay in
their own words. A change applies after a restart. The restart note has a "Restart now"
button where the updater has a restart path; it runs the normal quit flow, so drafts and
unsent mail are kept. The quoted-reply header ("On … wrote") stays English for now; "Re:" stays.

The locale is separate from the app language. Dates, times, numbers and the first day of week
follow the system region (`QLocale`). Month and weekday names and the order of named date
patterns follow the app language. `Format.qml` is the one helper: `Format.named(name, value)`
holds the named patterns (English keeps its exact output; other languages use their own order),
`Format.longDate`, `Format.shortTime`, `Format.weekdayName` and `Format.monthName` cover the
region patterns and names. AM/PM appears only where the region uses a 12-hour clock. `RelativeTime`
uses a locale of the app language (the region's when it speaks that language). Tests and captures
run in English unless they ask for a language, whatever the machine's language is.

`tools/l10n.py` is the workflow: `update` runs `lupdate` over `crates/app/qml` and `crates/ui/qml`
(no line numbers, stable order, finished translations kept, vanished entries marked); `check`
reports missing/unfinished texts and placeholder, HTML tag, ellipsis, non-breaking space,
keyboard-name and em-dash errors; `export <area>` and `import` move JSON with source, context,
file, line, developer comment and maximum useful length (`l10n-max: N` or `limits.json`).
`check` is for releases and agents, never a build step. A build-independent pseudo language
(`HYPERBOX_LANGUAGE=pseudo`) lengthens every translated text by about 35 % with accents for
tests and captures; generated date names stay English. Texts produced in Rust and shown by the
main windows are inventoried in `docs/l10n/rust-texts.md` for the follow-up.

German is the first target language with a small proof set (the Language setting row and the
mailbox names); other languages and the full German translation come later. Right-to-left
languages are out of scope.

## Why
The fork merges upstream almost daily, so English strings stay where upstream puts them and
translations stay in separate files. A separate region and language locale avoids mixed dates
("13. November" with an English clock, or English names with German order), and a single named
pattern table keeps the existing English screens exact.
