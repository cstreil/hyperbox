//! The Secret Service keyring on Linux ([`SecretService`]): GNOME Keyring, KWallet or KeePassXC on
//! the host, or the Secret portal's file keyring inside a Flatpak.

use std::collections::HashMap;

use hyperbox_core::contract::model::AccountId;
use hyperbox_core::contract::{BoxFuture, Error, Result};

use crate::secrets::{SecretKind, Secrets};

/// The desktop keyring through `oo7`: the Secret Service on the host (GNOME Keyring, KWallet),
/// or the Secret portal's file keyring inside a Flatpak. Each secret is an item in the default
/// collection with the attributes `xdg:schema=org.hyprpost.Account`, `application=hyprpost` (or
/// `hyprpost-<profile>` in a dev profile),
/// `account=<id>` and `kind=<kind>`.
pub struct SecretService {
    keyring: oo7::Keyring,
}

impl SecretService {
    /// Connects over D-Bus. No keyring service is [`Error::Storage`].
    pub async fn connect() -> Result<Self> {
        let keyring = oo7::Keyring::new().await.map_err(keyring_error)?;
        Ok(Self { keyring })
    }

    /// Checks that the keyring can take a secret now: a keyring service runs and its default
    /// collection is unlocked (the keyring may ask the person to unlock it). No service, or a
    /// refused unlock, is [`Error::Storage`].
    pub async fn ready(&self) -> Result<()> {
        self.keyring.unlock().await.map_err(keyring_error)
    }

    async fn store_secret(&self, account: AccountId, kind: SecretKind, secret: &str) -> Result<()> {
        self.keyring.unlock().await.map_err(keyring_error)?;
        let label = format!("{} account {}: {}", NAMES.label, account.0, kind.name());
        self.keyring
            .create_item(
                &label,
                &NAMES.attributes(account, kind),
                oo7::Secret::text(secret),
                true,
            )
            .await
            .map_err(keyring_error)
    }

    async fn load_secret(&self, account: AccountId, kind: SecretKind) -> Result<Option<String>> {
        self.keyring.unlock().await.map_err(keyring_error)?;
        let items = self
            .keyring
            .search_items(&NAMES.attributes(account, kind))
            .await
            .map_err(keyring_error)?;
        let Some(item) = items.first() else {
            return Ok(None);
        };
        let secret = item.secret().await.map_err(keyring_error)?;
        String::from_utf8(secret.as_bytes().to_vec())
            .map(Some)
            .map_err(|_| Error::Storage(format!("the {} in the keyring is not text", kind.name())))
    }

    async fn delete_secret(&self, account: AccountId, kind: SecretKind) -> Result<()> {
        // A locked collection hides its items from the search, and the delete would do nothing.
        self.keyring.unlock().await.map_err(keyring_error)?;
        self.keyring
            .delete(&NAMES.attributes(account, kind))
            .await
            .map_err(keyring_error)
    }
}

impl Secrets for SecretService {
    fn store<'a>(
        &'a self,
        account: AccountId,
        kind: SecretKind,
        secret: &'a str,
    ) -> BoxFuture<'a, Result<()>> {
        Box::pin(self.store_secret(account, kind, secret))
    }

    fn load(&self, account: AccountId, kind: SecretKind) -> BoxFuture<'_, Result<Option<String>>> {
        Box::pin(self.load_secret(account, kind))
    }

    fn delete(&self, account: AccountId, kind: SecretKind) -> BoxFuture<'_, Result<()>> {
        Box::pin(self.delete_secret(account, kind))
    }
}

/// The names of a keyring item. Never change one: stored secrets use them.
struct Names {
    /// The `xdg:schema`: keyring tools group and name items by it.
    schema: &'static str,
    application: &'static str,
    /// The item label starts with it.
    label: &'static str,
}

/// The names of Hyprpost items. A dev profile (`hyperbox_core::profile`) has its own
/// `application` and label, so it never reads or changes the release app's secrets.
const NAMES: Names = Names {
    schema: "org.hyprpost.Account",
    application: hyperbox_core::profile::SLUG,
    label: hyperbox_core::profile::FOLDER,
};

impl Names {
    /// The keyring item attributes of a secret.
    fn attributes(&self, account: AccountId, kind: SecretKind) -> HashMap<&'static str, String> {
        HashMap::from([
            ("xdg:schema", self.schema.to_owned()),
            ("application", self.application.to_owned()),
            ("account", account.0.to_string()),
            ("kind", kind.name().to_owned()),
        ])
    }
}

fn keyring_error(e: oo7::Error) -> Error {
    Error::Storage(format!("the keyring failed: {e}"))
}

/// The attributes of one item under the given names.
fn attributes_of(
    schema: &str,
    application: &str,
    account: &str,
    kind: &str,
) -> HashMap<&'static str, String> {
    HashMap::from([
        ("xdg:schema", schema.to_owned()),
        ("application", application.to_owned()),
        ("account", account.to_owned()),
        ("kind", kind.to_owned()),
    ])
}

/// Copies the items stored under the old name (`old_schema`, `old_application`) into this
/// profile's items. Keeps an item that already exists under the new name, verifies every copy by
/// reading it back, and leaves the old items in place. Returns whether the old name had items.
pub(crate) async fn copy_legacy(
    old_schema: &str,
    old_application: &str,
) -> std::result::Result<bool, String> {
    let keyring = oo7::Keyring::new()
        .await
        .map_err(|e| keyring_error(e).to_string())?;
    keyring
        .unlock()
        .await
        .map_err(|e| keyring_error(e).to_string())?;
    let old_attrs = HashMap::from([
        ("xdg:schema", old_schema.to_owned()),
        ("application", old_application.to_owned()),
    ]);
    let old_items = keyring
        .search_items(&old_attrs)
        .await
        .map_err(|e| keyring_error(e).to_string())?;
    if old_items.is_empty() {
        return Ok(false);
    }
    for item in old_items {
        let attrs = item
            .attributes()
            .await
            .map_err(|e| keyring_error(e).to_string())?;
        let (Some(account), Some(kind)) = (attrs.get("account"), attrs.get("kind")) else {
            continue;
        };
        let secret = item
            .secret()
            .await
            .map_err(|e| keyring_error(e).to_string())?;
        let new_attrs = attributes_of(NAMES.schema, NAMES.application, account, kind);
        if let Some(existing) = keyring
            .search_items(&new_attrs)
            .await
            .map_err(|e| keyring_error(e).to_string())?
            .first()
        {
            let kept = existing
                .secret()
                .await
                .map_err(|e| keyring_error(e).to_string())?;
            let stored = kept.as_bytes();
            if stored == secret.as_bytes() {
                continue;
            }
            // A secret of the new name is newer than the old one: keep it.
            log::info!(
                "the keyring already has a secret for account {account} ({kind}); the old item stays"
            );
            continue;
        }
        let label = format!("{} account {account}: {kind}", NAMES.label);
        let text = String::from_utf8(secret.as_bytes().to_vec())
            .map_err(|_| format!("the old secret for account {account} ({kind}) is not text"))?;
        keyring
            .create_item(&label, &new_attrs, oo7::Secret::text(&text), true)
            .await
            .map_err(|e| keyring_error(e).to_string())?;
        // Read the item back: the copy is only done when the keyring returns it unchanged.
        let copied = keyring
            .search_items(&new_attrs)
            .await
            .map_err(|e| keyring_error(e).to_string())?;
        let Some(copied) = copied.first() else {
            return Err(format!(
                "the keyring did not keep the secret for account {account} ({kind})"
            ));
        };
        let read_back = copied
            .secret()
            .await
            .map_err(|e| keyring_error(e).to_string())?;
        if read_back.as_bytes() != secret.as_bytes() {
            return Err(format!(
                "the keyring returned another secret for account {account} ({kind})"
            ));
        }
    }
    Ok(true)
}

#[cfg(test)]
mod tests {
    use hyperbox_core::contract::model::GrantId;

    use super::*;

    #[test]
    fn attributes_name_the_app_the_account_and_the_kind() {
        let attrs = NAMES.attributes(AccountId(7), SecretKind::Password);
        assert_eq!(attrs.len(), 4);
        assert_eq!(attrs["xdg:schema"], "org.hyprpost.Account");
        assert_eq!(attrs["application"], hyperbox_core::profile::SLUG);
        assert_eq!(attrs["account"], "7");
        assert_eq!(attrs["kind"], "password");
        assert_eq!(
            NAMES.attributes(AccountId(7), SecretKind::RefreshToken)["kind"],
            "refresh-token"
        );
    }

    /// Contract v13 names the OAuth secrets by `GrantId`; the keyring names stay the old ones,
    /// so every Account finds its secrets after the upgrade.
    #[test]
    fn each_grant_opens_the_secret_it_had_before() {
        let kind = |grant| NAMES.attributes(AccountId(7), SecretKind::from(grant))["kind"].clone();
        assert_eq!(kind(GrantId::Mail), "refresh-token");
        assert_eq!(kind(GrantId::CalendarRead), "calendar-refresh-token");
        assert_eq!(kind(GrantId::CalendarWrite), "calendar-write-refresh-token");
        assert_eq!(
            NAMES.attributes(AccountId(7), SecretKind::CalendarPassword)["kind"],
            "calendar-password"
        );
    }
}
