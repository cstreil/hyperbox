//! Installs the embedded translations for the chosen language before the first QML loads, and
//! tells `Hyperbox.Ui`'s `Language` singleton which language is in use. The choice follows
//! `HYPERBOX_LANGUAGE`, then the stored `appearance/language` setting, then the system language;
//! `hyperbox_core::language::choose` holds the rules.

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
        fn hyperbox_app_install_translators(language: &QString) -> QString;
        fn hyperbox_app_set_default_locale(locale_name: &QString);
    }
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
    let asked = QString::from(chosen.code());
    let effective = ffi::hyperbox_app_install_translators(&asked).to_string();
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
