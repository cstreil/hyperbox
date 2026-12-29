//! Mailboxes: what each one lists as a
//! query on the store, and the sidebar's list of an Account's Folders. Pure functions; the
//! bridge objects (`ThreadListModel`, `Mailboxes`) run them.

use hyperbox_core::archive;
use hyperbox_core::contract::model::{Account, AccountId, Folder, FolderRole};
use hyperbox_core::contract::query::{Clause, FolderRef, Query, Term};
use serde::Serialize;
use serde_json::Value;

use crate::i18n::{effective_language, tr};
use hyperbox_core::language::Language;

/// A mailbox the list can show, in one Account or in all of them.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub enum Mailbox {
    #[default]
    Inbox,
    Starred,
    Sent,
    Drafts,
    Archive,
    Spam,
    Trash,
    /// A Folder by its name (a Gmail label is a Folder, labels.md).
    Folder(String),
}

impl Mailbox {
    /// The mailbox of a sidebar key (`inbox`, `starred`, `sent`, `drafts`, `archive`, `spam`,
    /// `trash`), or of a Folder name when `folder` is not empty.
    pub fn parse(key: &str, folder: &str) -> Option<Self> {
        if !folder.is_empty() {
            return Some(Mailbox::Folder(folder.to_owned()));
        }
        Some(match key {
            "inbox" => Mailbox::Inbox,
            "starred" => Mailbox::Starred,
            "sent" => Mailbox::Sent,
            "drafts" => Mailbox::Drafts,
            "archive" => Mailbox::Archive,
            "spam" => Mailbox::Spam,
            "trash" => Mailbox::Trash,
            _ => return None,
        })
    }
}

/// The roles that put a Message somewhere other than the Archive. Gmail has no Archive label:
/// its Archive is the mail outside these (reading.md "Mailboxes").
const NOT_ARCHIVED: [FolderRole; 5] = [
    FolderRole::Inbox,
    FolderRole::Sent,
    FolderRole::Drafts,
    FolderRole::Trash,
    FolderRole::Spam,
];

fn clause(negated: bool, term: Term) -> Clause {
    Clause { negated, term }
}

fn role(negated: bool, role: FolderRole) -> Clause {
    clause(negated, Term::In(FolderRef::Role(role)))
}

/// The Folder an Account's Archive mailbox lists ([`archive_folder`]), else `None`: then it
/// lists the mail outside the other mailboxes.
pub fn archive_folder<'a>(account: &Account, folders: &'a [Folder]) -> Option<&'a Folder> {
    if archive::choice(&account.settings).is_some() {
        return archive::target(&account.settings, folders).folder();
    }
    folders.iter().find(|f| f.role == Some(FolderRole::Archive))
}

/// What `mailbox` lists. With `account`, only that Account's mail; `archive` is its Archive
/// Folder ([`archive_folder`]). Starred leaves out Trash and Spam, as a search does.
pub fn query(mailbox: &Mailbox, account: Option<AccountId>, archive: Option<&Folder>) -> Query {
    let mut clauses = match mailbox {
        Mailbox::Inbox => vec![role(false, FolderRole::Inbox)],
        Mailbox::Starred => vec![
            clause(
                false,
                Term::Is(hyperbox_core::contract::query::State::Starred),
            ),
            role(true, FolderRole::Trash),
            role(true, FolderRole::Spam),
        ],
        Mailbox::Sent => vec![role(false, FolderRole::Sent)],
        // Gmail keeps the Draft label on a discarded draft.
        Mailbox::Drafts => vec![
            role(false, FolderRole::Drafts),
            role(true, FolderRole::Trash),
        ],
        Mailbox::Spam => vec![role(false, FolderRole::Spam)],
        Mailbox::Trash => vec![role(false, FolderRole::Trash)],
        Mailbox::Archive => match archive.filter(|_| account.is_some()) {
            Some(f) if f.role == Some(FolderRole::Archive) => {
                vec![role(false, FolderRole::Archive)]
            }
            Some(f) => vec![clause(false, Term::In(FolderRef::Name(f.name.clone())))],
            None => NOT_ARCHIVED.iter().map(|r| role(true, *r)).collect(),
        },
        Mailbox::Folder(name) => vec![clause(false, Term::In(FolderRef::Name(name.clone())))],
    };
    if let Some(account) = account {
        clauses.push(clause(false, Term::Account(account)));
    }
    Query { clauses }
}

/// What `mailbox` lists over all Accounts: [`query`] without the Accounts that are out of the
/// unified mailboxes ([`in_unified`]).
pub fn unified_query(mailbox: &Mailbox, accounts: &[Account]) -> Query {
    let mut query = self::query(mailbox, None, None);
    query.clauses.extend(
        accounts
            .iter()
            .filter(|a| !in_unified(a))
            .map(|a| clause(true, Term::Account(a.id))),
    );
    query
}

/// Whether the Account's mail is in the unified mailboxes, their counts, the badge and the
/// new-mail notifications (Settings › the account › "Show in Unified Inbox"). On unless the
/// person turned it off.
pub fn in_unified(account: &Account) -> bool {
    account.settings[UNIFIED] != Value::Bool(false)
}

/// The Account's settings with its [`in_unified`] choice.
pub fn with_unified(settings: &Value, on: bool) -> Value {
    let mut settings = settings.clone();
    if !settings.is_object() {
        settings = Value::Object(Default::default());
    }
    if let Some(map) = settings.as_object_mut() {
        if on {
            map.remove(UNIFIED);
        } else {
            map.insert(UNIFIED.into(), Value::Bool(false));
        }
    }
    settings
}

const UNIFIED: &str = "unified";

/// How a sidebar row counts its mail (reading.md "Mailboxes"): unread for the Inbox and the
/// user's Folders, every thread for Drafts, nothing for the rest and for Gmail categories.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Counted {
    Unread,
    Total,
    None,
}

/// One row under an open Account in the sidebar.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Row {
    /// `inbox`, `starred` … for a mailbox; empty for a Folder.
    pub key: &'static str,
    /// The Folder's full name for its query (`Work/Clients`); empty for a mailbox.
    pub folder: String,
    /// What the row shows: the last part of a Folder path (`Clients`).
    pub label: String,
    pub icon: &'static str,
    /// 0 at the top level; 1 for a sub-folder, and so on.
    pub depth: usize,
    pub counted: Counted,
    /// A level of the tree with no Folder of its own: the server lists none, or it has a role
    /// (`Archive/2025` under the Archive mailbox). It only opens and closes.
    pub group: bool,
    /// It has rows under it.
    pub parent: bool,
}

/// The mailboxes every Account has, in sidebar order: key, label, icon, count.
pub const MAILBOXES: [(&str, &str, &str, Counted); 7] = [
    ("inbox", "Inbox", "inbox", Counted::Unread),
    ("starred", "Starred", "star", Counted::None),
    ("sent", "Sent", "send", Counted::None),
    ("drafts", "Drafts", "file", Counted::Total),
    ("archive", "Archive", "archive", Counted::None),
    ("spam", "Spam", "spam", Counted::None),
    ("trash", "Trash", "trash", Counted::None),
];

/// Gmail's inbox categories as the Gmail source lists them (label id, name), in Gmail's order.
/// They show as a group after Trash, with no count (owner decision).
const CATEGORIES: [&str; 4] = [
    "CATEGORY_PROMOTIONS",
    "CATEGORY_SOCIAL",
    "CATEGORY_UPDATES",
    "CATEGORY_FORUMS",
];

/// The translated label of a built-in mailbox row.
fn mailbox_label(key: &str, fallback: &str) -> String {
    match key {
        "inbox" => tr("Inbox"),
        "starred" => tr("Starred"),
        "sent" => tr("Sent"),
        "drafts" => tr("Drafts"),
        "archive" => tr("Archive"),
        "spam" => tr("Spam"),
        "trash" => tr("Trash"),
        _ => tr(fallback),
    }
}

/// The translated label of a built-in Folder (mailbox role or Gmail category), else `None`.
/// The English app keeps the server's own Folder name, such as "Deleted Items".
fn built_in_label(f: &Folder) -> Option<String> {
    if effective_language() == Language::English {
        return None;
    }
    match f.role {
        Some(FolderRole::Inbox) => Some(tr("Inbox")),
        Some(FolderRole::Sent) => Some(tr("Sent")),
        Some(FolderRole::Drafts) => Some(tr("Drafts")),
        Some(FolderRole::Archive) => Some(tr("Archive")),
        Some(FolderRole::Trash) => Some(tr("Trash")),
        Some(FolderRole::Spam) => Some(tr("Spam")),
        _ => match f.remote_id.as_str() {
            "CATEGORY_PROMOTIONS" => Some(tr("Promotions")),
            "CATEGORY_SOCIAL" => Some(tr("Social")),
            "CATEGORY_UPDATES" => Some(tr("Updates")),
            "CATEGORY_FORUMS" => Some(tr("Forums")),
            _ => None,
        },
    }
}

/// A Folder's label in the sidebar: its last path part, or its built-in name.
pub(crate) fn folder_label(f: &Folder) -> String {
    built_in_label(f).unwrap_or_else(|| f.name.rsplit('/').next().unwrap_or(&f.name).to_owned())
}

/// A Folder's full label in a thread header: its path, or its built-in name.
pub(crate) fn folder_full_label(f: &Folder) -> String {
    built_in_label(f).unwrap_or_else(|| f.name.clone())
}

/// The sidebar rows of an Account: its mailboxes, its Gmail categories, then the [`tree`] of
/// its own Folders.
pub fn rows(folders: &[Folder]) -> Vec<Row> {
    let mut rows: Vec<Row> = MAILBOXES
        .iter()
        .map(|&(key, label, icon, counted)| Row {
            key,
            folder: String::new(),
            label: mailbox_label(key, label),
            icon,
            depth: 0,
            counted,
            group: false,
            parent: false,
        })
        .collect();
    for id in CATEGORIES {
        if let Some(f) = folders.iter().find(|f| f.remote_id == id) {
            rows.push(folder_row(f, 0, Counted::None));
        }
    }
    rows.extend(tree(folders));
    rows
}

/// The Folders with no role A–Z, each sub-folder under its parent (`/` separates the parts of
/// a name). A parent that is no such Folder gets a `group` row. Folders with a role are
/// mailboxes of their own (Important stays hidden).
fn tree(folders: &[Folder]) -> Vec<Row> {
    let key = |name: &str| -> Vec<String> { name.split('/').map(str::to_lowercase).collect() };
    let mut own: Vec<(Vec<String>, &Folder)> = folders
        .iter()
        .filter(|f| f.role.is_none() && !CATEGORIES.contains(&f.remote_id.as_str()))
        .map(|f| (key(&f.name), f))
        .collect();
    own.sort_by(|a, b| a.0.cmp(&b.0));
    let mut rows: Vec<Row> = Vec::new();
    // The levels above the next row, as the last row has them.
    let mut open: Vec<String> = Vec::new();
    for (path, f) in own {
        let shared = open.iter().zip(&path).take_while(|(a, b)| a == b).count();
        let parts: Vec<&str> = f.name.split('/').collect();
        for depth in shared..path.len() - 1 {
            rows.push(Row {
                key: "",
                folder: parts[..=depth].join("/"),
                label: parts[depth].to_owned(),
                icon: "folder",
                depth,
                counted: Counted::None,
                group: true,
                parent: true,
            });
        }
        rows.push(folder_row(f, path.len() - 1, Counted::Unread));
        open = path;
    }
    for i in 1..rows.len() {
        rows[i - 1].parent = rows[i].depth > rows[i - 1].depth;
    }
    rows
}

fn folder_row(f: &Folder, depth: usize, counted: Counted) -> Row {
    Row {
        key: "",
        folder: f.name.clone(),
        label: folder_label(f),
        icon: "folder",
        depth,
        counted,
        group: false,
        parent: false,
    }
}

/// The query that counts a row of `account`.
pub fn row_query(row: &Row, account: &Account, folders: &[Folder]) -> Query {
    let mailbox = Mailbox::parse(row.key, &row.folder).unwrap_or(Mailbox::Inbox);
    query(&mailbox, Some(account.id), archive_folder(account, folders))
}

#[cfg(test)]
mod tests {
    use super::*;
    use hyperbox_core::contract::model::FolderId;

    fn folder(id: i64, remote_id: &str, name: &str, role: Option<FolderRole>) -> Folder {
        Folder {
            id: FolderId(id),
            account: AccountId(1),
            remote_id: remote_id.into(),
            name: name.into(),
            role,
        }
    }

    #[test]
    fn archive_is_the_archive_folder_or_the_mail_outside_the_other_mailboxes() {
        let imap = [folder(1, "Archive", "Archive", Some(FolderRole::Archive))];
        assert_eq!(
            query(&Mailbox::Archive, Some(AccountId(1)), imap.first()),
            Query {
                clauses: vec![
                    role(false, FolderRole::Archive),
                    clause(false, Term::Account(AccountId(1)))
                ]
            }
        );
        let gmail = query(&Mailbox::Archive, Some(AccountId(1)), None);
        assert_eq!(gmail.clauses.len(), 6);
        assert!(gmail.clauses[..5].iter().all(|c| c.negated));
        // All accounts: no Account clause, and the same rule for every Account.
        assert_eq!(
            query(&Mailbox::Archive, None, imap.first()).clauses.len(),
            5
        );
        // A chosen folder with no role: the Archive mailbox lists that folder.
        let chosen = folder(2, "Work/Done", "Done", None);
        assert_eq!(
            query(&Mailbox::Archive, Some(AccountId(1)), Some(&chosen)).clauses[0],
            clause(false, Term::In(FolderRef::Name("Done".into())))
        );
    }

    #[test]
    fn a_folder_lists_by_name_in_its_account() {
        let q = query(&Mailbox::Folder("Travel".into()), Some(AccountId(2)), None);
        assert_eq!(
            q.clauses,
            [
                clause(false, Term::In(FolderRef::Name("Travel".into()))),
                clause(false, Term::Account(AccountId(2)))
            ]
        );
        assert_eq!(
            Mailbox::parse("inbox", "Travel"),
            Some(Mailbox::Folder("Travel".into()))
        );
        assert_eq!(Mailbox::parse("outbox", ""), None);
    }

    #[test]
    fn unified_mailboxes_leave_out_the_accounts_turned_off() {
        let mut accounts = hyperbox_demo::demo_accounts();
        accounts[0].settings = serde_json::json!({ "sync_days": 30 });
        assert!(accounts.iter().all(in_unified), "on by default");
        assert_eq!(
            unified_query(&Mailbox::Starred, &accounts),
            query(&Mailbox::Starred, None, None)
        );

        accounts[1].settings = with_unified(&accounts[1].settings, false);
        accounts[0].settings = with_unified(&accounts[0].settings, false);
        assert!(!in_unified(&accounts[0]) && !in_unified(&accounts[1]));
        assert_eq!(accounts[0].settings["sync_days"], 30, "other settings stay");
        let q = unified_query(&Mailbox::Inbox, &accounts);
        assert_eq!(
            q.clauses[1..],
            [
                clause(true, Term::Account(accounts[0].id)),
                clause(true, Term::Account(accounts[1].id))
            ]
        );

        accounts[0].settings = with_unified(&accounts[0].settings, true);
        assert_eq!(accounts[0].settings, serde_json::json!({ "sync_days": 30 }));
    }

    #[test]
    fn english_keeps_the_servers_folder_name() {
        let trash = folder(1, "TRASH", "Deleted Items", Some(FolderRole::Trash));
        assert_eq!(folder_full_label(&trash), "Deleted Items");
        assert_eq!(folder_label(&trash), "Deleted Items");
        assert_eq!(rows(&[trash])[6].label, "Trash");
        let category = folder(2, "CATEGORY_PROMOTIONS", "Werbung", None);
        assert_eq!(folder_full_label(&category), "Werbung");
    }

    #[test]
    fn rows_are_mailboxes_then_categories_then_folders_a_to_z_with_children() {
        let folders = [
            folder(1, "INBOX", "Inbox", Some(FolderRole::Inbox)),
            folder(2, "IMPORTANT", "Important", Some(FolderRole::Important)),
            folder(3, "Label_3", "travel", None),
            folder(4, "Label_4", "Travel/2026", None),
            folder(5, "CATEGORY_SOCIAL", "Social", None),
            folder(6, "Label_6", "Legal", None),
            folder(7, "CATEGORY_PROMOTIONS", "Promotions", None),
        ];
        let shown: Vec<(String, usize, Counted)> = rows(&folders)
            .into_iter()
            .map(|r| (r.label, r.depth, r.counted))
            .collect();
        let names: Vec<&str> = shown.iter().map(|(l, ..)| l.as_str()).collect();
        assert_eq!(
            names,
            [
                "Inbox",
                "Starred",
                "Sent",
                "Drafts",
                "Archive",
                "Spam",
                "Trash",
                "Promotions",
                "Social",
                "Legal",
                "travel",
                "2026"
            ]
        );
        assert_eq!(shown[7].2, Counted::None, "a category has no count");
        assert_eq!(shown[11].1, 1, "a sub-folder is one level in");
        assert_eq!(shown[3].2, Counted::Total, "Drafts counts every thread");
    }

    /// A level that the server does not list as a folder, and one that is a mailbox (Archive),
    /// are groups; two folders with one name stay under their own parents.
    #[test]
    fn the_tree_has_a_group_for_each_level_without_a_folder() {
        let folders = [
            folder(1, "Archive", "Archive", Some(FolderRole::Archive)),
            folder(2, "Archive/2025", "Archive/2025", None),
            folder(3, "Work/North", "Work/North", None),
            folder(4, "Work/North/Bills", "Work/North/Bills", None),
            folder(5, "Work/South/Bills", "work/South/Bills", None),
            folder(6, "Travel", "Travel", None),
        ];
        let shown: Vec<(String, String)> = rows(&folders)[MAILBOXES.len()..]
            .iter()
            .map(|r| {
                let mark = match (r.group, r.parent) {
                    (true, _) => "*",
                    (_, true) => "+",
                    _ => "",
                };
                let label = format!("{}{}{mark}", "-".repeat(r.depth), r.label);
                (label, r.folder.clone())
            })
            .collect();
        let shown: Vec<(&str, &str)> = shown.iter().map(|(l, f)| (&**l, &**f)).collect();
        assert_eq!(
            shown,
            [
                ("Archive*", "Archive"),
                ("-2025", "Archive/2025"),
                ("Travel", "Travel"),
                ("Work*", "Work"),
                ("-North+", "Work/North"),
                ("--Bills", "Work/North/Bills"),
                ("-South*", "work/South"),
                ("--Bills", "work/South/Bills"),
            ]
        );
    }
}
