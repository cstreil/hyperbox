//! The Rust translation mechanism and the German reply quote line, in a process of its own:
//! installing a translator is process-wide, so this test must not run beside unit tests that
//! expect the English source text.

use cxx_qt_lib::QCoreApplication;
use hyperbox::compose::{Field, Kind, Recipient, Request};
use hyperbox::i18n::{install_language, tr, tr_args, trn};
use hyperbox::plain;
use hyperbox_core::contract::model::{
    AccountId, Address, Flags, MessageBody, MessageId, MessageMeta,
};

fn original() -> MessageMeta {
    MessageMeta {
        id: MessageId(7),
        account: AccountId(1),
        remote_id: "r".into(),
        message_id: Some("m2@example.com".into()),
        in_reply_to: Some("m1@example.com".into()),
        references: vec!["m1@example.com".into()],
        provider_thread: None,
        subject: "Flight change".into(),
        from: Address {
            name: Some("Lina Haddad".into()),
            email: "lina@example.com".into(),
        },
        reply_to: vec![],
        to: vec![],
        cc: vec![],
        bcc: vec![],
        // 2026-11-10 09:41 UTC, a Tuesday.
        date: 1_794_303_660,
        snippet: String::new(),
        flags: Flags::default(),
        folders: vec![],
        attachments: vec![],
        automated: false,
        list_post: None,
        size: 0,
        code: None,
    }
}

#[test]
fn translations_work_in_rust_and_the_german_quote_is_recognised() {
    let _app = QCoreApplication::new();

    // Without a translator the source stays English; an unknown text stays English in German too.
    assert_eq!(tr("Inbox"), "Inbox");
    assert_eq!(install_language("de"), "de");
    assert_eq!(tr("Inbox"), "Posteingang");
    assert_eq!(trn("%n invitations", 1), "1 Einladung");
    assert_eq!(trn("%n invitations", 5), "5 Einladungen");
    assert_eq!(
        tr_args("%1 stopped syncing", &[&"Work"]),
        "Abgleich mit Work beendet"
    );
    assert_eq!(tr("Not a translated text"), "Not a translated text");

    // A German reply writes the German quote line with a German date; the reader still sees
    // the line as a reply header, not as the sender's own text.
    let meta = original();
    let body = MessageBody {
        text: Some("Ist 9 Uhr okay?".into()),
        html: None,
        missing: false,
    };
    let request = Request {
        kind: Kind::Reply,
        account: 1,
        recipients: vec![Recipient {
            name: "Lina Haddad".into(),
            email: "lina@example.com".into(),
            field: Field::To,
            invalid: false,
        }],
        subject: "Re: Flight change".into(),
        text: "Danke!".into(),
        html: None,
        plain: false,
        message: 7,
        at: None,
        from: None,
        signature: None,
        quote_in_text: false,
        inline_files: vec![],
    };
    let draft = request.draft(Some((&meta, &body)), 0).expect("a reply");
    let line = "Am Di., 10. Nov. 2026 um 09:41 schrieb Lina Haddad <lina@example.com>:";
    assert!(draft.text.contains(line), "{}", draft.text);
    assert!(
        draft
            .html
            .as_deref()
            .is_some_and(|html| html.contains(&line.replace('<', "&lt;").replace('>', "&gt;"))),
        "{:?}",
        draft.html
    );

    let blocks = plain::blocks(&draft.text);
    let header = blocks
        .iter()
        .find(|b| b.text.starts_with("Am Di., 10. Nov. 2026 um 09:41"))
        .unwrap_or_else(|| panic!("no header block in {blocks:?}"));
    assert_eq!(header.kind, plain::Kind::Quote);
    assert_eq!(header.level, 0);
    let quoted = blocks
        .iter()
        .find(|b| b.text == "Ist 9 Uhr okay?")
        .unwrap_or_else(|| panic!("no quoted text in {blocks:?}"));
    assert_eq!(quoted.kind, plain::Kind::Quote);
    assert_eq!(quoted.level, 1);

    // Shared code used by agents and logs keeps its English errors; only the UI boundary
    // translates them.
    let runtime = tokio::runtime::Runtime::new().expect("tokio runtime");
    runtime.block_on(async {
        let dir = tempfile::tempdir().expect("temp dir");
        let store = hyperbox_store::SqliteStore::in_memory().expect("store");
        let engine = hyperbox_sync::Engine::open(
            Box::new(store),
            dir.path().join("queue.sqlite3"),
            std::time::Duration::from_secs(5),
        )
        .await
        .expect("engine");
        let error = match hyperbox::composer::drafts::editor_draft(
            &engine,
            "not-a-draft".into(),
            1,
            serde_json::json!({}),
            Address {
                name: None,
                email: "me@example.com".into(),
            },
        )
        .await
        {
            Ok(_) => panic!("bad draft accepted"),
            Err(error) => error,
        };
        assert_eq!(error.to_string(), "Could not read the draft.");
    });
}
