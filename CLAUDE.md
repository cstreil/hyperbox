# Hyprpost (fork): instructions for Claude and every agent

Every agent reads this file at the start. `AGENTS.md` points here. A rule that matters to more than one task goes here; a lesson about one area goes in that area's file in `docs/agents/` (see **Lessons**). Write each rule once, without history notes.

This is the user's personal fork (`cstreil/hyprpost`) of `daedlock/hyperbox`, published as **Hyprpost**. "The owner" in the ADRs, `docs/` and code comments is the upstream maintainer, Hossam. His machines and accounts do not exist here: the Mac mini, `agent-env`, `hb-win`, the self-hosted CI runner, Plane, and the design artifacts on claude.ai. Where another file tells you to use one of them, this file wins.

## Name and slogan
- The product is **Hyprpost**: an independent fork of Hyperbox by Hossam Saraya, not affiliated with him, Hyprland or Omarchy, under GPL-3.0-or-later. Write "Hyprpost" in sentences; lowercase `hyprpost` is the logo only. App ID and bundle ID `app.hyprpost.Hyprpost`; folder `Hyprpost`; binary `hyprpost`; repository `cstreil/hyprpost`; the texts in the code keep "Hyperbox" and `BrandTranslator` shows Hyprpost (docs/adr/fork-0004-name.md). The original project is "the original Hyperbox" or "Hyperbox by Hossam Saraya".
- The only slogan: "Hyper fast email client for the modern human, written in Rust." Use these words, unchanged, wherever a tagline goes.

## Communication
- Write to the user in the language the user writes in (usually German). Code, comments, UI copy, docs, ADRs, commits and PRs are in English, in ASD-STE100 Simplified Technical English.
- Ask only for a decision that is the user's: a new screen or component, a contract change, a real trade-off.
- Never do a destructive action without the user's approval: deleting files you did not make, any git operation that loses work, `tools/disk_clean.py --apply`.

## The repo
- `origin` is the fork, `upstream` is `daedlock/hyperbox`. The local `main` tracks `upstream/main`, so name the remote in each push: `git push origin <branch>`. Never push to `upstream`.
- `gh` can choose the parent repo in a fork. Pass `-R cstreil/hyprpost` to each `gh` command that writes. An issue, a comment or a PR on `daedlock/hyperbox` needs the user's explicit request; it then follows `CONTRIBUTING.md` (an accepted issue first).
- Commit, push and open a PR only when the user asks. Never rewrite or reset published history.
- To take over upstream changes: `git fetch upstream`, then merge `upstream/main`. On a conflict, keep the fork's version of this file, of `AGENTS.md`, and of the usage data default.
- The fork is public: never commit personal data (addresses, real mail, screenshots of real accounts) or secrets. Keys go in the gitignored `.env` (`.env.example`).
- `tools/hb.py`, `ci.py`, `slot.py` and `disk_clean.py` compare with `origin/main`. When the fork's `main` is behind upstream, they also count upstream's changes as yours: `git push origin main` first, with the user's approval.

## What this fork changes
- **It is named Hyprpost on the system** (docs/adr/fork-0004-name.md): app ID and bundle ID `app.hyprpost.Hyprpost`, folder `Hyprpost`, binary and URL scheme `hyprpost`, data folder `~/.hyprpost`, packages `Hyprpost-<version>-…`. The visible texts keep upstream's "Hyperbox" and one translator shows Hyprpost; a text about the original project says "original Hyperbox". `crates/app/src/name_migration.rs` is the one-time move from the old name (profile folder, keyring items, old Omarchy widget, autostart and launcher files); keep it small and removable.
- **Usage data is off by default** (docs/adr/0026). Nothing is recorded or sent until the person turns it on. Keep it so, also after a merge from upstream: `State::default()` in `crates/analytics/src/store.rs` and `AnalyticsRust::default()` in `crates/app/src/analytics.rs`. The first run shows no usage data notice.
- **Folders show as a tree.** A folder without a role has its full path as its name (`Work/Clients`) on IMAP and JMAP too, and the sidebar opens and closes each level. The tree comes from upstream's PR #893, without its folder choice, shared mailboxes and changed delete: compare with this version if upstream merges that PR.
- **Threads drag to a folder** in the sidebar (`RowDrag.qml`, `dropAction` in `ReaderActions.qml`; upstream's issue #537, open there). The handler sits in each row: over the whole list it takes the clicks.
- **Google accounts use an app password; no new Microsoft accounts**: Google sign-in in the browser is not part of this fork, and its builds have no Google client. `googleSignIn` stays `false` in `AddAccount.qml`, so every Google entry (the chooser, a typed Gmail address, a Google account from another mail app) opens the app password page (IMAP and SMTP, 16 letters). An app password needs 2-Step Verification on the Google account; accounts in Advanced Protection or with an admin that blocks app passwords cannot make one. `offersMicrosoft: false` where `Main.qml` and `SettingsPages.qml` make `AddAccount`: no Microsoft button, a typed Microsoft address is refused, and Microsoft accounts of other mail apps are not offered. Accounts already there keep working. Google Calendar needs the person's own Google app and is optional; mail works without it.
- **The UI is multilingual** (docs/adr/fork-0001-localization.md; it stays in place of upstream's loader of their ADR 0032: on a merge drop `tools/i18n.py`, `tst_Translation.qml`, `0032-translations.md`, the `i18n` step of `ci.py`, and upstream's own `.ts` files, and keep our `i18n.rs`, `cpp/i18n.*` and `translations()` in `build.rs`): English stays the upstream source, translations live in `crates/app/i18n/hyperbox_<lang>.ts` (`.qm` built with `lrelease` and embedded, with Qt's `qtbase_<lang>.qm` when present; every build path has `lrelease` or fails clearly, a tree with no `.ts` builds English). Settings › General › Language is System (default), English or Deutsch, applied after a restart (the restart button reuses the updater's path through the normal quit flow; drafts stay). The system region sets dates/times/numbers/first day of week and the app language sets names and named pattern order (`Format.named` in `Format.qml`); missing text falls back to English, an unknown stored value means System. `tools/l10n.py` has `update`, `check`, `export`, `import` (check is never a build step); `HYPERBOX_LANGUAGE=pseudo` is the pseudo language; tests and captures run in English unless they ask for a language. Keep upstream English strings unchanged when merging.
- **In Omarchy the app follows Omarchy's theme** (docs/adr/fork-0002-omarchy-theme.md): `crates/desktop/src/linux/omarchy.rs` finds the session (`OMARCHY_PATH` and Hyprland) and reads `~/.local/state/omarchy/current`, `hyperbox_tokens::exact` shows its colors as they are (text at 4.5:1 or more, not 7:1), and Settings › Appearance hides mode and themes behind "Use a different theme" (`appearance/ownTheme`, off by default). QML asks `Platform.desktopOwnsTheme` or `ThemeState.followsDesktop`, never for Omarchy. Every other desktop stays as upstream.
- **Hyprpost has a widget in Omarchy's bar** (docs/adr/fork-0003-omarchy-bar-widget.md): `crates/app/src/omarchy_bar.rs` makes the feed (unread threads, today's events, new since the popup was last open) and the `OmarchyBar` singleton, `crates/app/src/platform/linux/omarchy_bar.rs` serves it on `bar.sock` in the profile's folder and installs the plugin of `crates/app/data/omarchy-bar` (id `hyprpost.bar`) when the person turns on Settings › General › "Show in the Omarchy bar". `Platform::bar_widget` is `None` on every other desktop and in captures. The feed only gains fields: an older widget can read it for a moment after an update. The app writes each version of the widget's code in a folder of its own (`code-<hash>`), because the shell keeps the code of a path until it starts again. Hyprpost never changes the bar by itself. While a widget is connected, the tray item is Passive. The plugin is QML of the Omarchy shell (`qs.Ui`, its own `i18n/*.json`), so the rules for the app's QML do not apply to it; check it with `omarchy plugin validate` and look at it on the bar.
- **The macOS menu bar item opens a panel** (docs/adr/fork-0005-menu-bar-panel.md) with the feed of the Omarchy widget: `MenuBarPanel.qml`, its window in `Main.qml`, `crates/app/cpp/menubar_panel.mm`. A right click opens upstream's menu; an orange dot marks new mail.
- **Mailflare works over JMAP.** Its ids have a `~`, which RFC 8620 does not allow, and each address is a mailbox over its folders (`crates/jmap/src/session.rs`, `folders.rs`; the tests are in `tests/jmap/mailflare.rs`). It gives no `headers`, so `email.rs` makes them from the parsed properties. Since Mailflare 0.5.8 its web UI has labels, not folders, but its JMAP still files mail in a folder (`messages.folder_id`): mail moved there over JMAP shows nowhere in the web UI, and a label set there does not show over JMAP.
- **A calmer mail and calendar view.** Wide windows with the sidebar open have one navigation column with a Mail | Calendar switch, two-line thread rows, a reader with no cards, and secondary text at 4.5:1 or more (`Sidebar.qml`, `AppRail.qml`, `ListPane.qml`, `ThreadRow.qml`, `ReaderToolbar.qml`, `CalendarWeekPage.qml`, `CalendarWeekSidebar.qml`, shared sidebar components). Upstream changes there overwrite the look: keep it across a merge.
- **The calendar has an Agenda view.** Day, Week, Month and Agenda share the view switch, the keymap (`A`) and the saved view; Agenda lists loaded day chunks in a sticky-header list with a details pane on wide pages (`CalendarAgenda.qml`, `CalendarWeekPage.qml`, `CalendarToolbar.qml`, `crates/app/src/calendar_week/range.rs`). Upstream changes there overwrite it: keep it across a merge.
- **Releases come from the fork, with calendar versions and a split workflow.** The update feed and the release links name `cstreil/hyprpost` (`crates/app/src/updater.rs`, `updates.rs`, `UpdateStatus.qml`, `packaging/appimage/build.sh`, `smoke.sh`, `packaging/install.sh`, `docs/release.md`). Versions are `YYYY.M.N`, and `prepare` in `.github/workflows/release.yml` computes them from the fork's own `vYYYY.M.N` tags only and ignores upstream's `v0.1.x` tags. In the fork GitHub builds only Linux x86_64 and aarch64 into the draft release (`build-macos` and `publish` are skipped, as are Windows, AUR, manifests, winget, Discord and PostHog symbols, and both Linux AppImages get the smoke check). `packaging/macos/release.sh` on the owner's Mac starts the workflow, builds macOS arm64 from the tagged commit with `build.sh` and `smoke.sh`, uploads the DMG and update files, writes and verifies `SHA256SUMS` and `install.sh`, and publishes. It signs with the local Apple Development identity, proves the designated requirement equals `/Applications/Hyprpost.app` (or the one-time change from `/Applications/Hyperbox.app` with the same certificate), and installs pinned private tools (`.NET SDK 10.0.405`, `vpk 1.3.39-g8d2844f`, `dmgbuild 2.0.0`) in `~/.cache/hyperbox-release/`. There is no signing secret on GitHub. `packaging/macos/install-local.sh` keeps its build without an updater. Keep all this across a merge.

## Do a task
1. **Start**: read `CONTEXT.md` (glossary), the ADRs in `docs/adr/` that the task touches (follow them, or stop and report why one is wrong), and the `docs/agents/` file of each area you touch. `CONTRIBUTING.md` has the crate map.
2. **Work** in this checkout. For a change you will commit, use a branch `<type>/<short-name>`. Leave changes you did not make alone. `tools/slot.py` (worktrees with a warm `target/`) is only for parallel tasks: each slot needs many GB.
3. **Test the feature**: drive it in the running app (`hb.py run`, the demo) or with a QML test, in the states you touched. Then run the checks (see **Build and test**).
4. **Report**: what changed, which checks ran with which result, what did not run, and each open question. Extra work you find (an unrelated bug, a cleanup) goes in the report; do not start it.

## This machine
- A Mac with Apple silicon (M4, 10 cores, 16 GB). Run one cargo-heavy job at a time.
- **The user's own app is installed** (`/Applications/Hyperbox.app` until it is reinstalled as `/Applications/Hyprpost.app`) with real mail in `~/.hyprpost` (moved from `~/.hyperbox` at the first start). It is a release build of this fork, made with `packaging/macos/install-local.sh`; run that script only when the user asks for a new version. Never read, change or delete that folder, never start or stop that app. Never run another `--release` build or one with `HYPERBOX_PROFILE=release` without the user's approval: both use that folder. A debug build is the `Devel` profile (`~/.hyprpost-devel`; `~/.hyperbox-devel` before the rename, with its own Keychain items).
- **Qt** comes from Qt's own builds, version 6.12.0 as in the release. Homebrew's Qt does not work (`docs/agents/macos.md`), but its `qmake6` is on the `PATH`, so always set `QMAKE`. If `~/Qt/6.12.0` is missing, ask the user, then:

  ```sh
  uvx --from aqtinstall aqt install-qt mac desktop 6.12.0 clang_64 -O ~/Qt \
      -m qtpdf qtpositioning qtmultimedia qtshadertools
  ```
- **Set the environment** in each new shell before `cargo` or `hb.py`:

  ```sh
  export QMAKE=~/Qt/6.12.0/macos/bin/qmake
  export HYPERBOX_CAPTURE_BACKEND=software                      # QML tests: no window, no focus; offscreen has no GPU here
  command -v sccache >/dev/null || export CARGO_BUILD_RUSTC_WRAPPER=""   # .cargo/config.toml expects sccache
  ```
- **Clippy**: Homebrew's Rust is newer than CI's 1.95.0 (`.github/workflows/ci.yml`), so `hb.py gate` can stop at new lints in code you did not touch (`crates/desktop`). Check your crates with `cargo clippy -p <crate> --no-deps --all-targets -- -D warnings`, then run the gate's other steps one by one (`tools/ci.py --step test`, `--step qml`). Do not fix old code for a new lint without a request.
- **Tests run without windows** (`HYPERBOX_CAPTURE_BACKEND=software`, no `HYPERBOX_CAPTURE_PLATFORM`; `-j 4` works): the user works on this Mac. `HYPERBOX_CAPTURE_PLATFORM=cocoa HYPERBOX_CAPTURE_BACKEND=rhi` opens real windows that take the keyboard focus: only for captures and for a test that needs a window (`docs/agents/macos.md`), one at a time, and tell the user first.
- There is no Linux or Windows machine. Say in the report when a change to `platform/linux.rs`, `platform/windows.rs` or D-Bus code was not compiled or run.

## Build and test
- `hb.py check`: type-checks only the crates your branch changed. Search for every call site before the first check.
- `hb.py build capture` (or `app`, `bench`): builds only that binary. Never `--bins` or `--workspace`.
- **QML needs no build.** `hb.py qmltest tst_Name`, `hb.py qmltest --changed`, `hb.py capture driver.qml out.png` and `hb.py run` read QML from the source folders. A build is needed only for Rust or C++ changes; `hb.py` builds only a missing binary, so build it yourself after such a change.
- `hb.py test <crate> [filter]`: one crate's tests. Crates whose description says "No Qt" build without Qt.
- `hb.py gate`: fmt, clippy, the tests of the crates you touched and their users, and the QML tests that use what changed (`docs/ci.md`). Run it before a commit of a larger change. For a small one, fmt, clippy and the tests of the crates you touched are enough.
- The fork has no self-hosted runner: a PR job that needs Qt waits for one that never comes. The local checks count, not `ci-ok`.
- A test that passes only on its retry is FLAKY: fix it, or name it in the report. A QML speed test is `// nightly`.
- **No motion in QML tests**: they run with reduced motion and check the end state, never a frame in between (`docs/ci.md`).
- Bench and visual-regression runs happen when the user asks.
- **Waiting**: run a long step in the background with a time limit, never in a `sleep` loop.
- **Dev profile**: code that names the app ID, a data, config or cache folder, Qt's organization or a keyring name uses `hyperbox_core::profile`, never a literal.
- Test copies of the app run only with the demo (`hb.py run`) or a scratch home (`hb.py run --fresh`).

## Design
- The upstream design artifacts are private. The sources of truth here are the QML that exists, `crates/ui/README.md` (the component kit), `crates/tokens/data/` and the rules below. Never guess what an artboard shows.
- New UI (a screen, a pane, a component variant): describe it or show a capture, and get the user's approval before you build it. Use the kit's components first.
- **Tokens and icons** are in `crates/tokens/data/` (`tokens.json`, `icons.js`). After a change, `cargo run -p hyperbox-tokens --bin hyperbox-gen-theme` regenerates `Theme.qml` and `Icons.qml`. The color rules are the `audit` tests: `hb.py test hyperbox-tokens audit`.

### Design rules
- Look: Vercel/Geist monochrome, polished like Linear, dark-first, one electric-indigo accent. Radii 4/6/8/12/16. Accounts show a colored dot.
- Color: author every color in OKLCH, never rgba or hex in tokens. `fg`, `fg-muted` and every status or accent text keep at least 7:1 on every surface; only `fg-subtle` may go down to 4.5:1 (WCAG AA) on every surface where it can sit, including hover, selected and pressed. System theme: the palette comes from the desktop accent (docs/adr/0005).
- Design every state: hover, pressed, focus, selected, disabled, loading, empty, error. Capture every screen you touched, in both themes.
- Keyboard: full support, but no "keyboard-first" look. Shortcuts show only in tooltips, menus, the palette and the `?` sheet.
- Copy: glossary words are lowercase (account, thread, folder, draft), except proper names (Unified Inbox, Outbox). No contractions. "Hyperbox" is the subject when the app did or could not do something, never "we"; the provider by name when it did something ("Gmail asked Hyperbox to wait."); "you" only for the person's own state or step. The source text keeps "Hyperbox" and the translator shows Hyprpost; a text about the original project says "original Hyperbox". A toast is one short sentence with no final period; an error says what happened, then the next step. No em dashes.

## Engineering rules
- Rust core, thin cxx-qt 0.10 bridge, QML UI, Cargo only. tokio + rusqlite (FTS5). New accounts use IMAP and SMTP; the Gmail API serves existing accounts. Edition 2024, rust-version 1.89. GPL-3.0-or-later.
- Clean, modular, reusable code. No dead code, no speculative options, comments only where they say why.
- **Contracts** (`crates/core/src/contract/`, docs/adr/0006) change only with the user's approval. If one is wrong, stop and report; never work around it. A contract value that can mean two things is a bug: ask the user to split it.
- **Think Qt/QML, not web.**
- **Layouts, not geometry**: RowLayout/ColumnLayout/GridLayout, anchors, padding, spacing. No hand-computed `x`, `y`, `width`, `height`, except in a modal or a case docs/adr/0003 names.
- **GPU and frame rate**: everything renders through RHI with the threaded render loop; every frame fits the display refresh. docs/adr/0002, 0004.
- **No blocking work on the GUI thread** (D-Bus, files, network, SQLite): use a thread and `cxx_qt::Threading`.
- **Platform code lives in platform modules**: a `target_os` cfg in the app crate is written only in `crates/app/src/platform/`; other code asks `platform::current()`. The lint test `crates/app/tests/platform_cfg.rs` enforces it. A system choice that QML needs goes through `Platform`, never `Qt.platform.os`.
- **Keys come from the keymap** (docs/adr/0029): never write a key in QML. A shortcut is a `KeyAction { action: "<area>.<action>" }`; a new key is a new action in `crates/keymap/src/actions.rs`. `qml_literals.rs` fails on a key written anywhere else.
- **No real accounts, passwords, tokens or mail** in code, tests or tool runs. Tests use fakes and example.com addresses.
- **Done means verified**: the checks, and what you saw in the running app or a QML test. A check that did not run is not ticked.

### Builder self-check
Reviews found each of these once.
- Every failure maps to the contract kind that says what the app does (`Auth`, `Offline`, `Server` retry, `Rejected` never retry, `CursorExpired` full sync). A retried permanent error is a bug. Batches stop at the first error.
- Untrusted input (mail bytes, server JSON, user queries) never panics and never reaches SQL, headers or FTS syntax unescaped. A fuzz-style test exists.
- Network clients: rustls only, no redirects to other hosts, no URLs, tokens or ids in error text. Every client has a rate limiter; check the provider's current quota page first (`crates/gmail/src/quota.rs`).
- Mail heuristics get tests for both sides: real personal mail is not caught (list posts rewritten for DMARC, Proton headers), real machine mail is.
- Code that deletes or moves mail gets a test of its worst interrupted case: cut off mid-way, offline, restarted, with an old cursor.
- Each new test can fail: break the code once and see it fail. Undo the break with the reverse edit, never `git checkout -- <file>`.
- A screen that uses a kit component handles each of its signals, and a QML test clicks each control the screen wires and checks the result.

## Lessons
Read the file for each area you touch before you start. When you learn a lesson that will save another agent time, add it to the right file (short: the rule, then the reason).

| File | Area |
| --- | --- |
| `docs/agents/qml.md` | QML layouts, bindings, lists, popups, animations, scrolling, Settings, garbage collector |
| `docs/agents/qml-tests-and-captures.md` | QML tests, StepDriver, captures |
| `docs/agents/build.md` | sccache, cxx-qt, Qt upgrades, new QML files |
| `docs/agents/app-lifecycle.md` | Start, quit, D-Bus, desktop identity, the store on start, window chrome |
| `docs/agents/mail-rendering.md` | litehtml mail pages, the reader, PDF, rich text in the composer |
| `docs/agents/memory.md` | Measuring and reducing memory |
| `docs/agents/macos.md` | macOS builds, Objective-C++, macOS checks (skip the Mac mini and VNC steps) |
| `docs/agents/windows.md` | The Windows cross build, the VM, the title bar |
