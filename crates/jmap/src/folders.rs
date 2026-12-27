//! The folder list: `Mailbox/query` for the ids, page by page, then `Mailbox/get` in chunks
//! of `maxObjectsInGet` (RFC 8621 §2).
//!
//! A mailbox list that changed between two query pages (a new `queryState`) is `Server`: a
//! later try reads it whole. A missing folder would look like a deleted one to the engine.
//!
//! A folder without a role has its full path as its name (`Work/Clients`), from the `parentId`s:
//! the sidebar makes its tree from it, and two folders with one name stay apart.

use std::collections::{HashMap, HashSet};

use hyperbox_core::contract::model::FolderRole;
use hyperbox_core::contract::source::RemoteFolder;
use hyperbox_core::contract::{Error, Result};
use hyperbox_core::folder_names;
use serde::Deserialize;
use serde_json::json;

use crate::api::{Api, Call};
use crate::error;
use crate::session::is_id;

/// More folders than this is not a mailbox this crate lists.
const MAX_FOLDERS: usize = 10_000;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Query {
    query_state: String,
    ids: Vec<String>,
}

#[derive(Deserialize)]
struct Got {
    list: Vec<Mailbox>,
}

#[derive(Deserialize)]
struct Mailbox {
    id: String,
    #[serde(default)]
    name: Option<String>,
    #[serde(default)]
    role: Option<String>,
    #[serde(default, rename = "parentId")]
    parent_id: Option<String>,
}

pub(crate) async fn folders(api: &Api) -> Result<Vec<RemoteFolder>> {
    let session = api.session().await?;
    let account = session.account.clone();
    let page = session.limits.objects;

    let mut ids: Vec<String> = Vec::new();
    let mut seen = HashSet::new();
    let mut state: Option<String> = None;
    loop {
        let call = Call {
            name: "Mailbox/query",
            args: json!({ "accountId": account, "position": ids.len(), "limit": page }),
        };
        let answer = api.call(&[call]).await?.remove(0);
        let query: Query = serde_json::from_value(answer).map_err(|_| error::unreadable())?;
        if state.get_or_insert_with(|| query.query_state.clone()) != &query.query_state {
            return Err(changed());
        }
        let got = query.ids.len();
        for id in query.ids {
            if !is_id(&id) {
                return Err(error::unreadable());
            }
            if seen.insert(id.clone()) {
                ids.push(id);
            }
        }
        if ids.len() > MAX_FOLDERS {
            return Err(Error::Rejected(
                "this account has more folders than this app lists".into(),
            ));
        }
        if got < page {
            break;
        }
    }

    let calls: Vec<Call> = ids
        .chunks(page)
        .map(|chunk| Call {
            name: "Mailbox/get",
            args: json!({
                "accountId": account,
                "ids": chunk,
                "properties": ["id", "name", "role", "parentId"],
            }),
        })
        .collect();
    let mut mailboxes: Vec<Mailbox> = Vec::with_capacity(ids.len());
    for answer in api.call(&calls).await? {
        let got: Got = serde_json::from_value(answer).map_err(|_| error::unreadable())?;
        if got.list.iter().any(|m| !seen.contains(&m.id)) {
            return Err(error::unreadable());
        }
        mailboxes.extend(got.list);
    }
    Ok(named(&mailboxes))
}

/// The mailboxes as Folders, with their roles and paths.
fn named(mailboxes: &[Mailbox]) -> Vec<RemoteFolder> {
    let by_id: HashMap<&str, &Mailbox> = mailboxes.iter().map(|m| (m.id.as_str(), m)).collect();
    let root = root(mailboxes, &by_id);
    let parent = |m: &Mailbox| {
        let id = m.parent_id.as_deref().filter(|id| Some(*id) != root)?;
        by_id.get(id).copied()
    };
    let mut roles = HashSet::new();
    let mut folders: Vec<RemoteFolder> = mailboxes
        .iter()
        .filter(|m| Some(m.id.as_str()) != root)
        .map(|m| RemoteFolder {
            remote_id: m.id.clone(),
            name: m.name.clone().unwrap_or_default(),
            // Two folders with one role: the first keeps it.
            role: m
                .role
                .as_deref()
                .and_then(role)
                .filter(|role| roles.insert(*role)),
        })
        .collect();
    // A server that gives a mailbox no role (a self-hosted one, a folder made by hand): names
    // give the roles that no mailbox has; a localized one only at the top level.
    folder_names::assign_roles(&mut folders, |f| {
        by_id
            .get(f.remote_id.as_str())
            .is_some_and(|m| parent(m).is_none())
    });
    for folder in folders.iter_mut().filter(|f| f.role.is_none()) {
        let mut levels = Vec::new();
        let mut at = by_id.get(folder.remote_id.as_str()).copied();
        // The server's parents can make a circle: each mailbox is one level at most.
        while let Some(m) = at.filter(|m| levels.iter().all(|l: &&Mailbox| l.id != m.id)) {
            levels.push(m);
            at = parent(m);
        }
        let names: Vec<&str> = levels
            .iter()
            .rev()
            .map(|m| m.name.as_deref().unwrap_or_default())
            .collect();
        folder.name = names.join("/");
    }
    folders
}

/// The mailbox that only holds the account's own mailboxes, the Inbox too: Mailflare has one for
/// each address (`Ada <ada@example.com>`), with no mail in it. It is not a folder that people
/// made, so neither the list nor a path has it.
fn root<'a>(mailboxes: &'a [Mailbox], by_id: &HashMap<&str, &'a Mailbox>) -> Option<&'a str> {
    let inbox = mailboxes
        .iter()
        .find(|m| m.role.as_deref().and_then(role) == Some(FolderRole::Inbox))?;
    let root = by_id.get(inbox.parent_id.as_deref()?)?;
    (root.role.is_none() && root.parent_id.is_none()).then_some(root.id.as_str())
}

/// A JMAP mailbox role (the IANA "IMAP Mailbox Name Attributes" registry, lowercase).
fn role(role: &str) -> Option<FolderRole> {
    Some(match role.to_ascii_lowercase().as_str() {
        "inbox" => FolderRole::Inbox,
        "sent" => FolderRole::Sent,
        "drafts" => FolderRole::Drafts,
        "archive" => FolderRole::Archive,
        "trash" => FolderRole::Trash,
        "junk" => FolderRole::Spam,
        "all" => FolderRole::All,
        "flagged" => FolderRole::Starred,
        "important" => FolderRole::Important,
        _ => return None,
    })
}

fn changed() -> Error {
    Error::Server {
        message: "the folder list changed while this app read it".into(),
        retry_after: None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roles_map_from_the_registry_names() {
        for (name, want) in [
            ("inbox", FolderRole::Inbox),
            ("Sent", FolderRole::Sent),
            ("drafts", FolderRole::Drafts),
            ("archive", FolderRole::Archive),
            ("trash", FolderRole::Trash),
            ("junk", FolderRole::Spam),
            ("all", FolderRole::All),
            ("flagged", FolderRole::Starred),
            ("important", FolderRole::Important),
        ] {
            assert_eq!(role(name), Some(want), "{name}");
        }
        for name in ["", "spam", "subscribed", "inbox "] {
            assert_eq!(role(name), None, "{name}");
        }
    }
}
