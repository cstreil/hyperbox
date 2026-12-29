//! The person's own servers for booking and signature images: their addresses live in the
//! profile's settings file (under `booking` and `images`), their secrets in the keyring. A seed
//! is bound to the address it was saved for; a changed address drops the old one.

use std::path::Path;

use crate::app_settings;

/// Shared server settings groups in the settings file (`[booking]`, `[images]`).
pub(crate) const BOOKING: &str = "booking";
pub(crate) const IMAGES: &str = "images";
/// The address (`server`) and the address the keyring secret belongs to (`keyServer`,
/// `uploadKeyServer`, `signupKeyServer`).
pub(crate) const SERVER: &str = "server";

/// A server address: `https://host` (or `http://localhost` for a local test server), without a
/// login, path, query or fragment; empty clears it. Gives the base without a trailing slash.
pub(crate) fn normalize(input: &str) -> Result<String, &'static str> {
    let trimmed = input.trim();
    if trimmed.is_empty() {
        return Ok(String::new());
    }
    let url = url::Url::parse(trimmed).map_err(|_| "The server address is not valid.")?;
    if !url.username().is_empty() || url.password().is_some() {
        return Err("The server address must not hold a user name or password.");
    }
    match url.scheme() {
        "https" => {}
        "http"
            if matches!(
                url.host_str(),
                Some("localhost" | "127.0.0.1" | "::1" | "[::1]")
            ) => {}
        _ => {
            return Err(
                "The server address must start with https://. Plain http is allowed only for localhost.",
            );
        }
    }
    if url.query().is_some() || url.fragment().is_some() || url.path() != "/" {
        return Err("The server address must not hold a path, query or fragment.");
    }
    Ok(url.as_str().trim_end_matches('/').to_owned())
}

/// A secret that goes in a header: visible ASCII only, 1 to 512 characters.
pub(crate) fn valid_secret(secret: &str) -> bool {
    !secret.is_empty() && secret.len() <= 512 && secret.bytes().all(|b| (0x21..=0x7e).contains(&b))
}

/// The stored address of `group`, normalized; empty when none or unreadable.
pub(crate) fn stored(file: &Path, group: &str) -> String {
    let raw = app_settings::get(file, group, SERVER);
    normalize(&raw).unwrap_or_default()
}

/// The address a saved secret belongs to (empty when none).
pub(crate) fn key_server(file: &Path, group: &str, key_server_key: &str) -> String {
    app_settings::get(file, group, key_server_key)
}

pub(crate) fn write(file: &Path, group: &str, address: &str) {
    if !app_settings::set(file, group, SERVER, address) {
        log::warn!("settings: could not save the {group} server address");
    }
}

pub(crate) fn write_key_server(file: &Path, group: &str, key_server_key: &str, address: &str) {
    if address.is_empty() {
        let _ = app_settings::remove(file, group, key_server_key);
    } else if !app_settings::set(file, group, key_server_key, address) {
        log::warn!("settings: could not save the {group} key server");
    }
}

/// The signature image server address, for previews and mail HTML (empty when none).
pub(crate) fn images_base() -> String {
    match super::started() {
        Some(service) => stored(service.settings_file(), IMAGES),
        #[cfg(test)]
        None => String::new(),
        #[cfg(not(test))]
        None => stored(&hyperbox_core::profile::settings_file(), IMAGES),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn server_addresses_are_https_or_plain_localhost() {
        assert_eq!(normalize(""), Ok(String::new()));
        assert_eq!(
            normalize(" https://book.example.com/ "),
            Ok("https://book.example.com".into())
        );
        assert_eq!(
            normalize("https://img.example.com:8443/"),
            Ok("https://img.example.com:8443".into())
        );
        for ok in [
            "http://localhost:8787",
            "http://127.0.0.1:8787",
            "http://[::1]:8787",
        ] {
            assert!(normalize(ok).is_ok(), "{ok}");
        }
        for bad in [
            "book.example.com",
            "http://book.example.com",
            "ftp://book.example.com",
            "https://user:pw@book.example.com",
            "https://book.example.com/api",
            "https://book.example.com/?x=1",
            "https://book.example.com/#x",
            "https://",
        ] {
            assert!(normalize(bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn secrets_are_header_values() {
        assert!(valid_secret("abc-123_XYZ"));
        for bad in ["", "with space", "line\nbreak", &"k".repeat(513)] {
            assert!(!valid_secret(bad), "{bad:?}");
        }
    }
}

#[cfg(test)]
mod server_tests {
    use hyperbox_auth::MemorySecrets;
    use std::sync::Arc;

    #[test]
    fn image_server_credentials_belong_to_their_address() {
        let dir = tempfile::tempdir().unwrap();
        let secrets = Arc::new(MemorySecrets::new());
        let service = crate::service::tests::real_service(dir.path(), secrets);
        service.runtime.block_on(async {
            assert_eq!(
                service.image_server_settings().await,
                (String::new(), false)
            );
            assert_eq!(service.image_credentials().await, None);
            service
                .save_image_server("https://img.example.com", "old-upload")
                .await
                .unwrap();
            assert_eq!(
                service.image_credentials().await,
                Some(("https://img.example.com".into(), "old-upload".into()))
            );
            // The same address with an empty key keeps the saved key.
            service
                .save_image_server("https://img.example.com", "")
                .await
                .unwrap();
            assert_eq!(
                service.image_credentials().await,
                Some(("https://img.example.com".into(), "old-upload".into()))
            );
            // A changed address never gets the old upload key.
            service
                .save_image_server("https://other.example.com", "")
                .await
                .unwrap();
            assert_eq!(service.image_credentials().await, None);
            let _ = service
                .save_image_server("http://img.example.com", "k")
                .await
                .unwrap_err();
            let _ = service
                .save_image_server("https://other.example.com", "bad key")
                .await
                .unwrap_err();
            service
                .save_image_server("https://other.example.com", "new-upload")
                .await
                .unwrap();
            assert_eq!(
                service.image_credentials().await,
                Some(("https://other.example.com".into(), "new-upload".into()))
            );
            service.save_image_server("", "").await.unwrap();
            assert_eq!(service.image_credentials().await, None);
        });
    }
}
