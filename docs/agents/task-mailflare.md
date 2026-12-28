# Task: Mailflare as its own provider, with labels

For the agent that works on branch `feat/mailflare-labels`, on another computer. Read `CLAUDE.md` first; it wins over this file, except where this file is stricter. This file is a brief, not documentation: the integrator removes it before the merge.

## Rules of this branch

- Commit and push only `feat/mailflare-labels`, to `origin` (`cstreil/hyperbox`). The owner allowed these pushes. No force push after others may have read the branch.
- **Never merge into `main`, push `main`, tag or release.** The integrator (the owner's agent on his Mac) does this. A push to `main` stops a release that is in work.
- Never push, comment or open anything at `daedlock/hyperbox` (upstream).
- New code in new files where it makes sense; small diffs in existing files. The fork merges upstream often.
- English source texts in `qsTr()`, whole sentences with `%1`, no sentences from pieces. The German translation comes at the integration.
- No real address, server name, password, API key or mail in code, tests, fixtures, logs or commits. Use example.com and the fakes. Ask the owner for test access and keep it out of the repository.
- Never test against `~/.hyperbox`; a debug build uses its own profile (`CONTRIBUTING.md`).

## Goal

The owner's idea: Mailflare is a provider of its own that a person chooses by name in the account setup. Everything behind it then fits Mailflare, and later changes of Mailflare have one place in the code. On top of that, Mailflare's labels work in Hyperbox.

## What is known

- Mailflare works today as a generic JMAP account: the person types the server by hand (`jmap_server` in `crates/app/src/account_setup.rs`), and the account is saved as `ProfileId::Generic`.
- The current quirks are in `crates/jmap/src/session.rs` (ids with `~`), `folders.rs` (one mailbox over the folders of an address), `email.rs` (no `headers`), `submit.rs` (`Place::reads_bcc`: recipients come from the message, not the envelope) and `sync.rs`. Tests: `crates/jmap/tests/jmap/mailflare.rs`, built from what its server answered in December 2026.
- **Labels are not in Mailflare's JMAP**, as last seen: since 0.5.8 its web UI has labels instead of folders, but its JMAP still files mail in a folder. Mail moved over JMAP shows nowhere in the web UI, and a label set there does not show over JMAP. Check this again on the current version first.
- An idea that nobody has tested: read and set labels through Mailflare's MCP server or another API of it.

## Architecture

- Providers: `docs/adr/0016-provider-architecture.md`, `crates/providers/src/` (one file with a `Profile` for each provider), `ProfileId` in `crates/core/src/contract/model.rs`, the composition root `crates/backends/`.
- ADR 0016: a backend never sleeps, retries, stores, or branches on a provider name. So a Mailflare difference reaches `crates/jmap` as data (a capability or a quirk value given at build time) or as a wire signal, never as `if mailflare`.
- `MailSemantics.labels` means that a message can be in several folders (Gmail). Check whether Mailflare's labels fit it, with archive and move, before you use it.

## Order of work

1. **Find out, no code.** What do Mailflare's JMAP, MCP and other interfaces offer for labels: list, read for each message, set, remove, create, rename, delete, and changes since a point in time? Which sign-in does each need? Write the answers with their source and version into `docs/research/mailflare.md`. Do not guess; mark what you could not check.
2. **Plan.** At most one page in the same file: the provider profile, how labels sync offline and in both directions, what happens on a conflict or without a connection, and what the UI shows. Show it to the owner and wait for his yes before step 4.
3. **Provider, without labels.** Can start before the yes.
   - A `ProfileId` and a `crates/providers/src/mailflare.rs`. Many places match on `ProfileId`; let the compiler find them.
   - Mailflare can run on any domain, so its address says nothing: the person names the server, and the check finds out whether it is Mailflare from a wire signal, if there is a reliable one.
   - An account that is saved as `Generic` today must go on working, with no new sign-in and no lost or doubled mail. Say how it becomes a Mailflare account, and test it.
   - An older Hyperbox that reads the new profile value: find out what happens, and say so in the report.
   - `Mailflare` as a choice in the account setup, in the look of the others.
4. **Labels**, in the agreed plan. The UI last, after the new `main` (below).

## Changes that are on their way to `main`

- A release with the German translation. It touches many QML and Rust files, folder names and the sidebar too.
- Then upstream's changes. Fastmail over JMAP changes `crates/jmap`, `crates/backends`, `account_setup.rs` and `AddAccount.qml`: the same places as this task. Look at them early: `git fetch https://github.com/daedlock/hyperbox main` and `git log -p FETCH_HEAD -- crates/jmap crates/backends`.

Because of that, keep the changes in `AddAccount.qml` and `Sidebar.qml` small until the owner says that both are on `main`. Then merge `origin/main` into this branch and build the UI on it.

## Done when

- Tests against the JMAP fake cover: setup, the change from `Generic`, label sync in both directions, offline changes, and an answer that is lost on the way. Break the code once and see each new test fail.
- `cargo fmt --all --check`, clippy and the tests of the changed crates pass; UI pictures in dark and light from demo data.
- Pushed to `origin/feat/mailflare-labels`, with a short report to the owner: what works, what was tested against a real Mailflare and what only against the fake, what is open.
