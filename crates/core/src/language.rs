//! The app language: what the person chose (`appearance/language`), `HYPERBOX_LANGUAGE`, and
//! the system's language when the choice is System. A choice that is unknown or a system
//! language without a translation means System and English; a missing translation at run time
//! falls back to the source text.

/// A language Hyperbox has a translation for, or the pseudo language for tests.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Language {
    English,
    German,
    Pseudo,
}

impl Language {
    /// The language's code: the `.ts`/`.qm` suffix (`hyperbox_<code>.ts`) and the QML name.
    pub const fn code(self) -> &'static str {
        match self {
            Language::English => "en",
            Language::German => "de",
            Language::Pseudo => "pseudo",
        }
    }
}

/// The language to install before the first QML loads.
///
/// `stored` is the `appearance/language` setting (or `None`); `env` is `HYPERBOX_LANGUAGE`
/// (`en`, `de`, `pseudo` or `system`); `system_ui_languages` is `QLocale::system().uiLanguages()`
/// in its order. An unknown stored value means System; a system language Hyperbox has no
/// translation for means English.
pub fn choose(stored: Option<&str>, env: Option<&str>, system_ui_languages: &[String]) -> Language {
    let normalize = |value: &str| value.trim().to_ascii_lowercase();
    if let Some(chosen) = env.map(normalize).filter(|value| !value.is_empty()) {
        return match chosen.as_str() {
            "en" => Language::English,
            "de" => Language::German,
            "pseudo" => Language::Pseudo,
            // `system` and an unknown override both ask for the system language.
            _ => system_language(system_ui_languages),
        };
    }
    match stored.map(normalize).as_deref() {
        Some("en") => Language::English,
        Some("de") => Language::German,
        // System, an empty value and an unknown stored value mean the system's language.
        _ => system_language(system_ui_languages),
    }
}

/// The translation of the system's language, if Hyperbox has one; else English.
fn system_language(ui_languages: &[String]) -> Language {
    let primary = ui_languages
        .first()
        .map(|tag| tag.split(['-', '_', '.']).next().unwrap_or_default())
        .unwrap_or_default()
        .to_ascii_lowercase();
    match primary.as_str() {
        "de" => Language::German,
        _ => Language::English,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn langs(tags: &[&str]) -> Vec<String> {
        tags.iter().map(|tag| (*tag).to_owned()).collect()
    }

    #[test]
    fn system_en_de_and_an_unsupported_language() {
        assert_eq!(
            choose(None, None, &langs(&["de-DE", "de"])),
            Language::German
        );
        assert_eq!(
            choose(Some("system"), None, &langs(&["en-US", "en"])),
            Language::English
        );
        assert_eq!(
            choose(Some("system"), None, &langs(&["fr-FR", "fr"])),
            Language::English
        );
        assert_eq!(choose(None, None, &[]), Language::English);
    }

    #[test]
    fn known_stored_values_and_unknown_stored_value_means_system() {
        let german = langs(&["de-DE"]);
        let english = langs(&["en-US"]);
        assert_eq!(choose(Some("en"), None, &german), Language::English);
        assert_eq!(choose(Some("de"), None, &english), Language::German);
        // "An unknown stored value means System", so it follows the system language, not English.
        assert_eq!(choose(Some("fr"), None, &german), Language::German);
        assert_eq!(choose(Some(""), None, &german), Language::German);
        assert_eq!(choose(Some("fr"), None, &english), Language::English);
    }

    #[test]
    fn the_environment_wins_and_understands_system_and_pseudo() {
        let german = langs(&["de-DE"]);
        assert_eq!(choose(Some("de"), Some("en"), &german), Language::English);
        assert_eq!(
            choose(Some("en"), Some("pseudo"), &german),
            Language::Pseudo
        );
        assert_eq!(choose(Some("en"), Some("de"), &german), Language::German);
        assert_eq!(
            choose(Some("en"), Some("system"), &german),
            Language::German
        );
        assert_eq!(choose(Some("en"), Some("fr"), &german), Language::German);
        assert_eq!(choose(Some("en"), Some("  "), &german), Language::English);
    }

    #[test]
    fn codes_match_the_translation_files() {
        assert_eq!(Language::English.code(), "en");
        assert_eq!(Language::German.code(), "de");
        assert_eq!(Language::Pseudo.code(), "pseudo");
    }
}
