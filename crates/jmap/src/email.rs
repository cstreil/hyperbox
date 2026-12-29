//! An Email object (RFC 8621 §4.1) as the contract's types: a `RemoteSummary`, flags and
//! folders. The object is the server's JSON, so each part is checked:
//!
//! - Every id is a JMAP `Id` (`is_id`), else the object is unreadable.
//! - `mailboxIds` has at least one mailbox (§4.1.1); `keywords` give the four flags.
//! - The header section is made from the `headers` property (the Raw form keeps the folding):
//!   a field name of printable ASCII without a colon, a value whose line breaks are folds. No
//!   value can end the section or start a new field.
//! - Mailflare gives no `headers`. Then the section is made from the parsed properties
//!   (`from`, `subject`, `messageId`, …, §4.1.2 and §4.1.3).

use std::collections::BTreeMap;

use hyperbox_core::contract::Result;
use hyperbox_core::contract::model::Flags;
use hyperbox_core::contract::source::RemoteSummary;
use serde::Deserialize;
use serde_json::{Map, Value};

use crate::error;
use crate::session::is_id;

/// The properties of a summary.
pub(crate) const SUMMARY: &[&str] = &[
    "id",
    "threadId",
    "mailboxIds",
    "keywords",
    "size",
    "receivedAt",
    "preview",
    "headers",
    "from",
    "replyTo",
    "to",
    "cc",
    "bcc",
    "subject",
    "messageId",
    "inReplyTo",
    "references",
];
/// The properties of a flag and folder change.
pub(crate) const STATE: &[&str] = &["id", "mailboxIds", "keywords"];

/// The most header fields copied, and their bytes.
const MAX_FIELDS: usize = 500;
const MAX_HEADER_BYTES: usize = 256 << 10;
/// The longest snippet, in characters (`preview` is at most 256, §4.1.4).
const SNIPPET_CHARS: usize = 256;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub(crate) struct Email {
    pub id: String,
    #[serde(default)]
    thread_id: Option<String>,
    mailbox_ids: BTreeMap<String, Value>,
    #[serde(default)]
    keywords: BTreeMap<String, Value>,
    #[serde(default)]
    size: Option<u64>,
    #[serde(default)]
    received_at: Option<String>,
    #[serde(default)]
    preview: Option<String>,
    #[serde(default)]
    headers: Option<Vec<Header>>,
    /// The parsed header properties, read only when there is no `headers`.
    #[serde(flatten)]
    parsed: Map<String, Value>,
}

#[derive(Deserialize)]
struct Header {
    name: String,
    value: String,
}

impl Email {
    /// One object of a `/get` list.
    pub(crate) fn parse(value: &Value) -> Result<Self> {
        let email = Email::deserialize(value).map_err(|_| error::unreadable_json(value))?;
        if !is_id(&email.id) {
            return Err(error::unreadable());
        }
        email.folders()?;
        Ok(email)
    }

    /// The mailboxes that hold it: at least one (RFC 8621 §4.1.1).
    pub(crate) fn folders(&self) -> Result<Vec<String>> {
        let folders: Vec<String> = self
            .mailbox_ids
            .iter()
            .filter(|(_, on)| **on == Value::Bool(true))
            .map(|(id, _)| id.clone())
            .collect();
        if folders.is_empty() || !folders.iter().all(|id| is_id(id)) {
            return Err(error::unreadable());
        }
        Ok(folders)
    }

    pub(crate) fn in_folder(&self, folder: &str) -> bool {
        self.mailbox_ids.get(folder) == Some(&Value::Bool(true))
    }

    /// The four flags from the keywords (§4.1.1: case-insensitive, `true` only).
    pub(crate) fn flags(&self) -> Flags {
        let has = |name: &str| {
            self.keywords
                .iter()
                .any(|(k, on)| k.eq_ignore_ascii_case(name) && *on == Value::Bool(true))
        };
        Flags {
            seen: has("$seen"),
            starred: has("$flagged"),
            answered: has("$answered"),
            draft: has("$draft"),
        }
    }

    pub(crate) fn received(&self) -> Option<i64> {
        let at = self.received_at.as_deref()?;
        at.parse::<jiff::Timestamp>().ok().map(|t| t.as_second())
    }

    pub(crate) fn summary(self, arrived: bool) -> Result<RemoteSummary> {
        let headers = match self.headers.as_deref() {
            Some(headers) if !headers.is_empty() => header_section(headers),
            _ => header_section(&parsed_headers(&self.parsed)),
        };
        Ok(RemoteSummary {
            arrived,
            provider_thread: self.thread_id.clone().filter(|t| is_id(t)),
            folders: self.folders()?,
            flags: self.flags(),
            received: self.received(),
            headers,
            snippet: snippet(self.preview.as_deref().unwrap_or_default()),
            size: self.size.unwrap_or(0),
            remote_id: self.id,
        })
    }
}

/// The header fields that the parsed properties stand for. Their text is decoded, so a value
/// is UTF-8 (RFC 6532).
fn parsed_headers(email: &Map<String, Value>) -> Vec<Header> {
    let list = |key: &str| {
        email
            .get(key)
            .and_then(Value::as_array)
            .into_iter()
            .flatten()
    };
    let address = |address: &Value| {
        let email = address["email"].as_str()?.trim();
        if email.is_empty() || email.contains(|c: char| c.is_whitespace() || "<>,;\"".contains(c)) {
            return None;
        }
        Some(match address["name"].as_str().map(str::trim) {
            None | Some("") => format!("<{email}>"),
            Some(name) => {
                let name = name.replace('\\', "\\\\").replace('"', "\\\"");
                format!("\"{name}\" <{email}>")
            }
        })
    };
    let message_id = |id: &Value| {
        let id = id.as_str()?.trim().trim_matches(['<', '>']);
        (!id.is_empty()).then(|| format!("<{id}>"))
    };
    let mut fields: Vec<(&str, String)> = Vec::new();
    for (name, key) in [
        ("From", "from"),
        ("Reply-To", "replyTo"),
        ("To", "to"),
        ("Cc", "cc"),
        ("Bcc", "bcc"),
    ] {
        let all: Vec<String> = list(key).filter_map(address).collect();
        fields.push((name, all.join(", ")));
    }
    let subject = email.get("subject").and_then(Value::as_str);
    fields.push(("Subject", subject.unwrap_or_default().to_owned()));
    for (name, key) in [
        ("Message-ID", "messageId"),
        ("In-Reply-To", "inReplyTo"),
        ("References", "references"),
    ] {
        let all: Vec<String> = list(key).filter_map(message_id).collect();
        fields.push((name, all.join(" ")));
    }
    fields
        .into_iter()
        .filter(|(_, value)| !value.is_empty())
        .map(|(name, value)| Header {
            name: name.to_owned(),
            value: format!(" {value}"),
        })
        .collect()
}

/// The header section of the message, with the empty line that ends it.
fn header_section(headers: &[Header]) -> Vec<u8> {
    let mut out = String::new();
    for header in headers.iter().take(MAX_FIELDS) {
        let name = header.name.trim();
        let name_ok = (1..=76).contains(&name.len())
            && name.bytes().all(|b| b.is_ascii_graphic() && b != b':');
        if !name_ok {
            continue;
        }
        let line = format!("{name}:{}\r\n", folded(&header.value));
        if out.len() + line.len() > MAX_HEADER_BYTES {
            break;
        }
        out.push_str(&line);
    }
    out.push_str("\r\n");
    out.into_bytes()
}

/// A Raw header value with each line break made a fold (CRLF and a space): no empty line, no
/// line that starts a new field. A bare CR and a NUL become spaces.
fn folded(value: &str) -> String {
    let mut out = String::with_capacity(value.len());
    for (i, line) in value.split('\n').enumerate() {
        let line = line.strip_suffix('\r').unwrap_or(line);
        let line = line.replace(['\r', '\0'], " ");
        if i > 0 {
            if line.trim().is_empty() {
                continue;
            }
            out.push_str("\r\n");
            if !line.starts_with([' ', '\t']) {
                out.push(' ');
            }
        }
        out.push_str(&line);
    }
    out
}

fn snippet(preview: &str) -> String {
    let words: Vec<&str> = preview.split_whitespace().collect();
    let out = words.join(" ");
    match out.char_indices().nth(SNIPPET_CHARS) {
        Some((end, _)) => out[..end].to_owned(),
        None => out,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn email(headers: Value) -> RemoteSummary {
        let value = json!({
            "id": "e1", "threadId": "t1", "mailboxIds": { "mb-inbox": true },
            "keywords": { "$seen": true, "$Flagged": true, "$draft": false },
            "size": 1234, "receivedAt": "2026-11-20T09:00:00Z", "preview": "Hi\r\n  all",
            "headers": headers,
        });
        Email::parse(&value).unwrap().summary(false).unwrap()
    }

    #[test]
    fn an_email_maps_to_a_summary() {
        let s = email(json!([
            { "name": "From", "value": " Sam <sam@example.com>" },
            { "name": "Subject", "value": " Plan\r\n for Friday" },
        ]));
        assert_eq!(s.remote_id, "e1");
        assert_eq!(s.provider_thread.as_deref(), Some("t1"));
        assert_eq!(s.folders, ["mb-inbox"]);
        assert_eq!(
            s.flags,
            Flags {
                seen: true,
                starred: true,
                answered: false,
                draft: false
            }
        );
        assert_eq!(s.received, Some(1_795_165_200));
        assert_eq!(s.snippet, "Hi all");
        assert_eq!(s.size, 1234);
        assert_eq!(
            s.headers,
            b"From: Sam <sam@example.com>\r\nSubject: Plan\r\n for Friday\r\n\r\n"
        );
    }

    #[test]
    fn a_header_value_cannot_end_the_section_or_add_a_field() {
        let s = email(json!([
            { "name": "Subject", "value": " Hi\r\nBcc: evil@example.com\r\n\r\nbody\n\nX: 1\r" },
            { "name": "X-Evil: 1\r\nBcc", "value": " x" },
            { "name": "", "value": " x" },
            { "name": "To", "value": " a\0b\rc@example.com" },
        ]));
        let text = String::from_utf8(s.headers).unwrap();
        assert_eq!(
            text,
            "Subject: Hi\r\n Bcc: evil@example.com\r\n body\r\n X: 1\r\nTo: a b c@example.com\r\n\r\n"
        );
    }

    /// `headers` missing: the parsed properties give the same Message, odd names included, and
    /// no value adds a field.
    #[test]
    fn an_email_without_headers_is_read_from_its_parsed_properties() {
        let value = json!({
            "id": "e1", "mailboxIds": { "mb": true },
            "from": [{ "name": "Straße, \"Chef\" \\ Söhne", "email": "sam@example.com" }],
            "replyTo": [{ "name": null, "email": "answers@example.com" }],
            "to": [
                { "name": "Lina", "email": "lina@example.com" },
                { "name": "x", "email": "a@example.com>\r\nBcc: evil@example.com" },
                { "email": "omar@example.com" },
            ],
            "cc": null,
            "subject": "Grüße: Rechnung\r\nBcc: evil@example.com",
            "messageId": ["m1@example.com"],
            "inReplyTo": ["<m0@example.com>"],
            "references": ["r1@example.com", "m0@example.com"],
        });
        let s = Email::parse(&value).unwrap().summary(false).unwrap();
        let account = hyperbox_core::contract::model::AccountId(1);
        let (meta, _) = hyperbox_mime::parse(&s.headers, account, "e1", None).unwrap();
        assert_eq!(meta.from.name.as_deref(), Some("Straße, \"Chef\" \\ Söhne"));
        assert_eq!(meta.from.email, "sam@example.com");
        assert_eq!(meta.reply_to[0].email, "answers@example.com");
        let to: Vec<_> = meta.to.iter().map(|a| a.email.as_str()).collect();
        assert_eq!(to, ["lina@example.com", "omar@example.com"]);
        assert!(meta.cc.is_empty() && meta.bcc.is_empty());
        assert!(
            meta.subject.starts_with("Grüße: Rechnung"),
            "{}",
            meta.subject
        );
        assert_eq!(meta.message_id.as_deref(), Some("m1@example.com"));
        assert_eq!(meta.in_reply_to.as_deref(), Some("m0@example.com"));
        assert_eq!(meta.references, ["r1@example.com", "m0@example.com"]);
    }

    #[test]
    fn an_email_without_a_mailbox_or_with_a_bad_id_is_unreadable() {
        for bad in [
            json!({ "id": "e1", "mailboxIds": {} }),
            json!({ "id": "e1", "mailboxIds": { "mb": false } }),
            json!({ "id": "e/1", "mailboxIds": { "mb": true } }),
            json!({ "id": "e1", "mailboxIds": { "../x": true } }),
            json!({ "id": "e1" }),
            json!([]),
        ] {
            assert!(Email::parse(&bad).is_err(), "{bad}");
        }
    }
}
