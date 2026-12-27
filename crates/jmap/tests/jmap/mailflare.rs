//! An account as Mailflare gives it (its `plugin-app-email`, December 2026): ids with a `~`, an
//! address in the identity id, and every mailbox under one that stands for the address. And the
//! folder paths that `parentId` gives on any server.

use hyperbox_conformance::jmap::{FakeJmap, email, mailbox, raw};
use hyperbox_core::contract::model::FolderRole;
use hyperbox_core::contract::source::{Action, Change, MailSource, MailSubmission};
use serde_json::{Value, json};

use super::client;

fn child(id: &str, name: &str, role: Option<&str>, parent: &str) -> Value {
    let mut mailbox = mailbox(id, name, role);
    mailbox["parentId"] = json!(parent);
    mailbox
}

async fn mailflare() -> FakeJmap {
    let fake = FakeJmap::start().await;
    {
        let mut state = fake.state();
        state.mailboxes = vec![
            mailbox("mb1", "Lina <lina@example.com>", None),
            child("mb1~inbox", "Inbox", Some("inbox"), "mb1"),
            child("mb1~drafts", "Drafts", Some("drafts"), "mb1"),
            child("mb1~sent", "Sent", Some("sent"), "mb1"),
            child("mb1~archive", "Archive", Some("archive"), "mb1"),
            child("mb1~junk", "Spam", Some("junk"), "mb1"),
            child("mb1~trash", "Trash", Some("trash"), "mb1"),
            child("mb1~f~fld_1", "Travel", None, "mb1"),
            child("mb1~f~fld_2", "Clients/North", None, "mb1"),
        ];
        state.identities = vec![json!({
            "id": "mb1~lina@example.com",
            "email": "lina@example.com",
        })];
        state.blobs.insert("msg~e1".into(), raw("e1"));
    }
    let mut mail = email("e1", "mb1~inbox", "2026-12-20T08:00:00Z");
    mail["blobId"] = json!("msg~e1");
    // Mailflare has no `headers` property, only the parsed ones.
    let mail_fields = mail.as_object_mut().unwrap();
    mail_fields.remove("headers");
    mail_fields.insert(
        "from".into(),
        json!([{ "name": "Jürgen Groß", "email": "sam@example.com" }]),
    );
    mail_fields.insert("subject".into(), json!("Ihre Bestellbestätigung"));
    fake.add_email(mail);
    fake
}

/// The names of the folders without a role, in the server's order.
async fn own_names(fake: &FakeJmap) -> Vec<String> {
    let folders = client(fake).folders().await.unwrap();
    folders
        .into_iter()
        .filter(|f| f.role.is_none())
        .map(|f| f.name)
        .collect()
}

#[tokio::test]
async fn the_address_is_no_folder_and_no_level_of_a_path() {
    let fake = mailflare().await;
    let folders = client(&fake).folders().await.unwrap();
    assert!(folders.iter().all(|f| f.remote_id != "mb1"));
    assert_eq!(folders.iter().filter(|f| f.role.is_some()).count(), 6);
    assert_eq!(own_names(&fake).await, ["Travel", "Clients/North"]);
}

/// A second address of one app password: its mailboxes stay apart from the first one's, which
/// have the roles.
#[tokio::test]
async fn a_second_address_is_a_level_of_its_own() {
    let fake = mailflare().await;
    fake.state().mailboxes.extend([
        mailbox("mb2", "shop@example.com", None),
        child("mb2~inbox", "Inbox", Some("inbox"), "mb2"),
    ]);
    let folders = client(&fake).folders().await.unwrap();
    let inbox: Vec<_> = folders
        .iter()
        .filter(|f| f.role == Some(FolderRole::Inbox))
        .map(|f| f.remote_id.as_str())
        .collect();
    assert_eq!(inbox, ["mb1~inbox"]);
    assert_eq!(
        own_names(&fake).await,
        [
            "Travel",
            "Clients/North",
            "shop@example.com",
            "shop@example.com/Inbox"
        ]
    );
}

#[tokio::test]
async fn mail_syncs_opens_moves_and_goes_to_the_trash() {
    let fake = mailflare().await;
    let jmap = client(&fake);
    let page = jmap.sync(None, 50).await.unwrap();
    let in_inbox = page.changes.iter().any(
        |c| matches!(c, Change::Summary(s) if s.remote_id == "e1" && s.folders == ["mb1~inbox"]),
    );
    assert!(in_inbox, "{:?}", page.changes);
    let headers = page.changes.iter().find_map(|c| match c {
        Change::Summary(s) => Some(String::from_utf8_lossy(&s.headers)),
        _ => None,
    });
    assert_eq!(
        headers.as_deref(),
        Some("From: \"Jürgen Groß\" <sam@example.com>\r\nSubject: Ihre Bestellbestätigung\r\n\r\n")
    );
    assert_eq!(jmap.body("e1").await.unwrap(), raw("e1"));

    let to_travel = Action::Move {
        remote_id: "e1".into(),
        add: vec!["mb1~f~fld_1".into()],
        remove: vec!["mb1~inbox".into()],
    };
    jmap.apply(&to_travel).await.unwrap();
    let mailboxes = || fake.state().emails[0]["mailboxIds"].clone();
    assert_eq!(mailboxes(), json!({ "mb1~f~fld_1": true }));
    // The path is a JSON pointer: a `~` in it is `~0`.
    let calls = fake.calls();
    let patch = &calls.last().unwrap()[0][1]["update"]["e1"];
    assert_eq!(patch["mailboxIds/mb1~0inbox"], Value::Null);
    assert_eq!(patch["mailboxIds/mb1~0f~0fld_1"], json!(true));

    let trash = Action::Trash {
        remote_id: "e1".into(),
    };
    jmap.apply(&trash).await.unwrap();
    assert_eq!(mailboxes(), json!({ "mb1~trash": true }));
}

/// Mailflare takes the recipients from the imported message, not from the envelope: the Bcc
/// stays in it, or those people get nothing.
#[tokio::test]
async fn a_message_is_sent_with_its_bcc_and_moves_to_sent() {
    let fake = mailflare().await;
    let raw = b"From: Lina <lina@example.com>\r\nTo: omar@example.com\r\n\
        Bcc: sam@example.com\r\nSubject: Plans\r\nMessage-ID: <plans@example.com>\r\n\r\n\
        See you.\r\n";
    client(&fake).send(raw, None).await.unwrap();
    let state = fake.state();
    assert_eq!(state.submissions[0]["identityId"], "mb1~lina@example.com");
    let sent = state.emails.last().unwrap();
    assert_eq!(sent["mailboxIds"], json!({ "mb1~sent": true }));
    let stored = &state.blobs[sent["blobId"].as_str().unwrap()];
    assert!(String::from_utf8_lossy(stored).contains("Bcc: sam@example.com"));
}

/// A server with folders in folders: the name is the path. A parent that the server does not
/// list ends it, and parents in a circle do not hang.
#[tokio::test]
async fn a_nested_folder_has_its_full_path() {
    let fake = FakeJmap::start().await;
    fake.state().mailboxes.extend([
        child("mb-2026", "2026", None, "mb-travel"),
        child("mb-may", "May", None, "mb-2026"),
        child("mb-old", "2026", None, "mb-archive"),
        child("mb-lost", "Lost", None, "mb-gone"),
        child("mb-a", "A", None, "mb-b"),
        child("mb-b", "B", None, "mb-a"),
        child("mb-self", "Self", None, "mb-self"),
    ]);
    assert_eq!(
        own_names(&fake).await,
        [
            "Travel",
            "Travel/2026",
            "Travel/2026/May",
            "Archive/2026",
            "Lost",
            "B/A",
            "A/B",
            "Self"
        ]
    );
}
