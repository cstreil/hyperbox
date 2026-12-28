# Mailflare: labels and the interfaces that reach them

Date: 2026-12-28. For the task in `docs/agents/task-mailflare.md`.

**Sources.** `coworkinc/mailflare` at `6bd59fe` (version 0.6.5, three commits after the tag; cited as `core:`) and the Email app in its own repository, `coworkinc/plugin-app-email` 1.0.4 (cited as `app:`, paths below `src/`). Release 0.6.5 itself pins the Email app 1.0.0; this file did not compare 1.0.0 with 1.0.4.

**How sure is each statement.** [live]: seen on a local throwaway instance (Node build with SQLite, example.com, no real DNS). [code]: read in the source, not run. [open]: not checked. Nothing here was tested against a Mailflare on Cloudflare or the owner's server.

## Short answer

- JMAP gives the **names** of labels, but never says **which mail has which label**, also in 0.6.5.
- **One API key with the scopes `jmap` and `read` can read them**: JMAP for the mail, `GET /api/v1/messages?q=label:"Name"` for the messages of a label. [code]
- **Only the MCP server can set labels** for a program. It needs its own key: the app password of JMAP does not work there. [live]
- Mailflare's own Mac app does not solve this either (see "Mailflare's own client").
- **No interface reports label changes** since a point in time. A client must ask for the full list again. [code]

## What a label is

- A label is a row in `folders` (name of 1 to 80 characters, one of 8 colors). It belongs to one mailbox (address), and all people with access to that mailbox share it. There are no nested labels. `core:src/db/schema/index.ts:300-346` [code]
- `conversation_labels` attaches a label to a **conversation**, not to a message. A new reply has the label at once. [live]
- A label does not move mail. Archive keeps it. [live] Trash and spam keep it too. [code]
- Labels replaced folders in 0.5.8 (`core:changelog/0.5.8.md`). The migration made labels from all filed mail and emptied `messages.folder_id`. `core:drizzle/migrations/0111_conversation_labels.sql` [code]

## What each interface offers

| | JMAP | MCP (`/mcp`) | REST of the web UI (`/api/…`, without `/api/v1`) |
| --- | --- | --- | --- |
| Sign-in | App password or API key with `jmap` | Key made with "Allow MCP access"; scopes `mcp:read`, `mcp:organize` | Browser session only: 401 for an app password [live] |
| List labels | Yes, as mailboxes `<mailbox>~f~<label>`, no color [live] | `list_labels`, with color [live] | `GET /api/folders?mailboxId=` |
| Labels of a message | **No** [live] | Not directly: `search_emails` with `label:"Name"` gives the messages of one label [live] | `GET /api/messages` and `/api/messages/{id}/labels` [live] |
| Set, remove | **No** | `set_conversation_label` [live: set] | `PUT /api/messages/{id}/labels` |
| Create | `Mailbox/set` [live] | No | `POST /api/folders` |
| Rename | `Mailbox/set`; assignments stay [live] | No | `PATCH /api/folders` |
| Delete | `Mailbox/set`; **see the traps** [live] | No | `DELETE /api/folders?id=` |
| Changes since | Names: `Mailbox/changes`. Assignments: **no**, the state stays the same [live] | No | No |

Message ids are the same in all three (`app:jmap/email-objects.ts:113`). [live for JMAP and MCP]

**`GET /api/v1/messages`** is the one label route for a normal API key (`Bearer`, scope `read`). It has the same search as the web UI, so `q=label:"Name"` works, with `mailboxId` and at most 100 messages, newest first. It has no cursor (the next page needs `before:`), it does not name the labels of a message, and it sends the full rows. The person can give one key `jmap` and `read` together (`core:src/lib/api/scopes.ts:6`, `core:src/app/api/api-keys/route.ts`); an app password has no `read`. `core:src/app/api/v1/messages/route.ts` [code]

REST with a session is not a way for Hyperbox: it needs the account password, and possibly a second factor or a bot check, every 30 days (`core:src/app/api/auth/login/route.ts`, `core:src/lib/auth/session.ts:8`). A session also opens the whole account. [code]

### MCP details

- JSON-RPC over HTTP POST with `Authorization: Bearer ep_…`. `tools/call` works without `initialize`. `Accept` must name `application/json` and `text/event-stream`, or the answer is 406. The answer is an event stream. [live]
- The person makes the key in **Settings → API keys**, chooses its mailboxes, and confirms with the password (`core:docs/email-assistant-and-mcp.md:9`). Hyperbox cannot make it. [code]
- `mcp:read` also reads all mail of those mailboxes; `mcp:organize` also moves mail. There is no scope for labels only. [code]
- `set_conversation_label {mailboxId, messageId, labelId, applied}` changes one label and answers with all labels of the conversation. A repeat changes nothing. [live] It needs more than read-only access. [code]
- `search_emails` gives at most 50 messages, newest first. It returns `nextCursor` but **ignores a cursor**. [live] The next page needs `before:YYYY-MM-DD` in the query, which has a step of one day. [code]
- Names match without regard to case. [live] A name with a `"` cannot be asked for (`core:src/lib/search/query-utils.ts`). [code]
- Limit: 120 requests in 60 seconds for each key on Cloudflare, then 429 (`core:wrangler.jsonc`). A server without that binding has no limit. [code]

### No other way

Webhooks (`core:src/lib/email/webhooks.ts:9-14`) and the realtime socket (`core:src/lib/realtime/types.d.ts`) have no label event. JMAP push follows the JMAP state, which a label does not change. A JMAP text search for `label:"Name"` finds nothing [live]. There is no IMAP server (`core:src/lib/auth/app-passwords.ts`). [code]

## Mailflare's own client

The Mac app (`hieunc229/mailflare-macos` at `6859fbe`) uses the Rust core `hieunc229/mailflare-core` at `38e57e8`. [code]

- Mail goes over **JMAP only**, with `Email/changes`, a local SQLite store and a queue for offline changes: the same design as Hyperbox.
- Sign-in: `POST /api/auth/device` with the account password, and a code for two-step sign-in, gives a device key with the scope `jmap` (`src/device.rs`). It has access to all mailboxes and the person can revoke it. Hyperbox could offer the same.
- **It has no Mailflare labels.** It shows the label mailboxes as folders, and "label" in its code means Gmail. A move sets `mailboxIds` to the one target (`src/actions.rs`), so it has trap 1 below. Deleting a "folder" sends `Mailbox/set` destroy with the text "Messages in it move to Trash" (`src/folders.rs`), so it has trap 2 too.

## How to know that a server is Mailflare

`GET /jmap/session` without sign-in answers 401 with `WWW-Authenticate: Basic realm="Mailflare JMAP", Bearer`. [live] The text is there since the first JMAP server, 0.2.1 (`3655f616`). [code] The session after sign-in names neither product nor version. [live] A proxy that changes this header hides the server; then only the choice of the person tells it.

## Traps for Hyperbox today

1. **A move into a label's mailbox hides the mail.** JMAP sets `folder_id`; the mail leaves the web inbox and does not show on the label's page. [live] A move back to the inbox repairs it. [live] Drag to a folder does this in Hyperbox now.
2. **`Mailbox/set` destroy deletes a label that is in use**, also without `onDestroyRemoveEmails`: the server counts only `folder_id`. All assignments are lost. [live] Hyperbox sends no `Mailbox/set` today; it must not start without its own question to the person.
3. **An email has exactly one mailbox.** Two `mailboxIds` are refused with `invalidProperties`. [live]

## Open

- The owner's server: its version, and whether a proxy changes the 401 header.
- `before:` paging, more than 50 mails with one label in one day, and a shared mailbox (without a folder, the search leaves out mail that other users sent).
- The official image could not be pulled (GHCR refused it), and the Dockerfile at this commit does not build. The test instance came from the source with two build fixes: a missing `COPY` of `scripts/plugin-version-prompt-utils.mjs`, and `"use client"` in `src/design-system/primitives/dialog-replace-host.ts`.

## Plan (proposal, waits for the owner's yes)

**Provider.** `ProfileId::Mailflare` and `crates/providers/src/mailflare.rs`, JMAP only, the person types the server. The setup check reads the 401 header above. A saved `Generic` JMAP account gets one such request; on a match only its `profile` changes. Account id, password, mail and sync cursor stay, so there is no sign-in and no new download. Mailflare differences reach `crates/jmap` as values from `crates/backends`, not as a provider name.

**Labels in two steps.** *Read:* the person signs in with an API key with `jmap` and `read` in place of the app password; one key, no new secret. With only an app password, mail works and labels do not show. *Set:* an optional "MCP key" in the account's settings, kept in the keyring as a new `SecretKind`. Without it labels are read-only. In both cases a move into a label's mailbox is not offered, which ends trap 1.

**Model: a label is a Folder, as in Gmail.** The store already keeps a message in several folders, and `Action::Move { add, remove }` already carries "add a label" (`add: [label], remove: []`). So no new table and no new action. `crates/jmap` splits a move: `~f~` ids go to MCP, all others to `Email/set`. `MailSemantics` needs `labels: true` with `archive: MoveToArchive`, a pair that no provider has today; its reads in `crates/sync` and `crates/app` need a check and tests first.

**Server to Hyperbox.** Every few minutes, and on a manual refresh: list the labels, then search each one, page by page. The sync cursor keeps the last known assignment, so only differences become `Change::Folders`; each JMAP folder change gets its labels added, or the sync would wipe them. A list that is not complete adds labels but never removes one.

**Hyperbox to server, offline, conflicts.** The queue that exists keeps a change, shows it at once and protects it from a sync. A label counts for the whole conversation, so Hyperbox shows it on all of its messages. Setting is safe to repeat after a lost answer. Each label is separate: the last change wins, others stay. A deleted label gives "Label not found": the change is undone and the person gets a message. A refused MCP key stops only labels, never mail.

**What the UI shows.** Labels in the sidebar under their address; a drop on one adds the label and leaves the mail in place; "Labels" in the thread menu, with check marks; label names in the thread row and the reader. Create, rename and delete stay in Mailflare at first.

**Risks.** (1) The poll costs one request per label and page. (2) The assignments make the cursor larger; measure this before the merge. (3) The MCP tools are made for assistants and can change; a change must switch labels off, not mail. (4) `/api/v1/messages` sends full mail bodies, so the first read of a large label is slow.

**Decisions for the owner**

1. Labels read-only with one key first, or also setting them with the second (MCP) key? In both cases, a request to Mailflare for labels in JMAP is worth it: it would make the detours unnecessary, for its own app too.
2. A Hyperbox without the new `ProfileId` cannot read the account list and **does not start** (`crates/store/src/accounts.rs`, from reading the code). Is "no way back to an older version" acceptable? If not, the account stays `Generic` in the store with a mark in `mail.discovered`.
3. Are labels as Folders right, with create, rename and delete left out at first?
