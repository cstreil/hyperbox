//! Installs the embedded translations for the chosen language before the first QML loads, and
//! tells `Hyperbox.Ui`'s `Language` singleton which language is in use. The choice follows
//! `HYPERBOX_LANGUAGE`, then the stored `appearance/language` setting, then the system language;
//! `hyperbox_core::language::choose` holds the rules.

use std::fmt::{self, Write as _};

use cxx_qt_lib::QString;
use hyperbox_core::language::{self, Language};
use hyperbox_core::profile;

#[cxx_qt::bridge]
mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("i18n.h");
        fn hyperbox_app_stored_language(settings_file: &QString) -> QString;
        fn hyperbox_app_system_languages() -> QString;
        fn hyperbox_app_install_translators(language: &QString, brand: &QString) -> QString;
        fn hyperbox_app_set_default_locale(locale_name: &QString);
        fn hyperbox_app_tr(source: &QString) -> QString;
        fn hyperbox_app_trn(source: &QString, n: i32) -> QString;
    }
}

/// Translates `source` in the `Rust` context for the installed app language. Returns `source`
/// when no translation is installed or found, and before a `QCoreApplication` exists. Safe from
/// any thread: translators are installed once before the first worker starts.
pub fn tr(source: &str) -> String {
    if source.is_empty() {
        return String::new();
    }
    ffi::hyperbox_app_tr(&QString::from(source)).to_string()
}

/// Translates `source` with `n` for its plural form (`%n`). Fills `%n` after the lookup, so it
/// also works before a `QCoreApplication` exists.
pub fn trn(source: &str, n: i64) -> String {
    if source.is_empty() {
        return String::new();
    }
    let qt_n = i32::try_from(n).unwrap_or(i32::MAX);
    let text = ffi::hyperbox_app_trn(&QString::from(source), qt_n).to_string();
    text.replace("%n", &n.to_string())
}

/// Translates `source`, then fills `%1`, `%2`, … with `args` in one pass (values are never
/// scanned for placeholders again).
pub fn tr_args(source: &str, args: &[&(dyn fmt::Display + Sync)]) -> String {
    fill(&tr(source), args)
}

/// Like [`tr_args`], with a plural form for `n`.
pub fn trn_args(source: &str, n: i64, args: &[&(dyn fmt::Display + Sync)]) -> String {
    fill(&trn(source, n), args)
}

/// Fills `%1`, `%2`, … in `template` with `args`. A placeholder with no argument stays as it is.
fn fill(template: &str, args: &[&(dyn fmt::Display + Sync)]) -> String {
    if args.is_empty() {
        return template.to_owned();
    }
    let mut out = String::with_capacity(template.len() + 16);
    let bytes = template.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' {
            let start = i;
            i += 1;
            if i < bytes.len() && bytes[i] == b'L' {
                i += 1;
            }
            let digits = i;
            while i < bytes.len() && bytes[i].is_ascii_digit() {
                i += 1;
            }
            if i > digits
                && let Ok(number) = template[digits..i].parse::<usize>()
                && (1..=args.len()).contains(&number)
            {
                let _ = write!(out, "{}", args[number - 1]);
                continue;
            }
            out.push_str(&template[start..i]);
            continue;
        }
        let ch = template[i..]
            .chars()
            .next()
            .expect("valid character boundary");
        out.push(ch);
        i += ch.len_utf8();
    }
    out
}

/// Chooses the language, installs its translators (and Qt's own when present) and returns the
/// language that is in effect: `"en"` when the translation is missing. Call after the
/// `QGuiApplication` exists and before a QML engine loads anything.
pub fn install_translations() -> String {
    let settings = profile::settings_file();
    let settings = QString::from(settings.to_string_lossy().as_ref());
    let stored = ffi::hyperbox_app_stored_language(&settings).to_string();
    let stored = (!stored.is_empty()).then_some(stored);
    let system = ffi::hyperbox_app_system_languages().to_string();
    let system: Vec<String> = system
        .lines()
        .filter(|line| !line.is_empty())
        .map(str::to_owned)
        .collect();
    let env = std::env::var("HYPERBOX_LANGUAGE").ok();
    let chosen = language::choose(stored.as_deref(), env.as_deref(), &system);
    install_language(chosen.code())
}

/// Installs the translators for `language` ("de", "pseudo", or anything else for English) and
/// returns the language in effect. Tests use it; the app chooses in [`install_translations`].
pub fn install_language(language: &str) -> String {
    let asked = QString::from(language);
    // The tests of upstream read its name in the texts: they run with HYPERBOX_BRAND=Hyperbox.
    let brand = std::env::var("HYPERBOX_BRAND");
    let brand = QString::from(brand.as_deref().unwrap_or(profile::BRAND));
    let effective = ffi::hyperbox_app_install_translators(&asked, &brand).to_string();
    hyperbox_ui::set_language(&effective);
    effective
}

/// Makes Qt's default locale `name` (`"en_GB"` in captures and tests), so QML code that asks
/// `Qt.locale()` formats dates in English whatever the Mac's language is. The app leaves it to
/// the system.
pub fn set_default_locale(name: &str) {
    ffi::hyperbox_app_set_default_locale(&QString::from(name));
}

/// The language currently installed, for tests: `"en"`, `"de"` or `"pseudo"`.
pub fn effective_language() -> Language {
    let code = hyperbox_ui::language_name();
    match code.as_str() {
        "de" => Language::German,
        "pseudo" => Language::Pseudo,
        _ => Language::English,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Without a QCoreApplication the source comes back as it is, and `%n` is still filled.
    #[test]
    fn without_an_application_the_source_stays() {
        assert_eq!(tr("Inbox"), "Inbox");
        assert_eq!(trn("%n invitations", 5), "5 invitations");
        assert_eq!(
            tr_args("%1 stopped syncing", &[&"Work"]),
            "Work stopped syncing"
        );
    }
}
