#pragma once

#include <QtCore/QString>

// The app's language and its embedded translations (crates/app/i18n/*.ts, built to .qm and
// embedded as :/i18n/). Call after QGuiApplication exists and before a QML engine loads.

// The stored `appearance/language` value from the profile's settings file, or an empty string.
QString hyperbox_app_stored_language(const QString &settings_file);

// The system's UI languages, in Qt's order, one per line.
QString hyperbox_app_system_languages();

// Installs the translators for `language` ("de" or "pseudo") and returns what is in effect:
// "de" when the translation loaded, "pseudo" for pseudo, else "en" (the source text). Every text
// names the app `brand` where its source says "Hyperbox".
QString hyperbox_app_install_translators(const QString &language, const QString &brand);

// Sets Qt's default locale, for captures and tests (they run in English whatever the Mac's
// language is). The app itself leaves it to the system.
void hyperbox_app_set_default_locale(const QString &locale_name);

// Translates `source` in the context "Rust" for the installed app language. Safe from any
// thread and before a QCoreApplication exists: without one, or with no translation, it returns
// `source`.
QString hyperbox_app_tr(const QString &source);

// Like `hyperbox_app_tr`, and picks the plural form for `n` when `source` has `%n`.
QString hyperbox_app_trn(const QString &source, int n);
