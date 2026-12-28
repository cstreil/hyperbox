// env: HYPERBOX_LANGUAGE=de
// Run by crates/app/tests/qml.rs with HYPERBOX_LANGUAGE=de: the German proof set is installed,
// a missing translation falls back to English, and date names follow the app language.
import QtQuick
import Hyperbox.Ui

Item {
    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }

    Component.onCompleted: {
        check(Language.name === "de", "the installed language is German, got " + Language.name)
        check(Format.language === "de", "Format follows Language, got " + Format.language)
        // The settings row proof set.
        check(qsTranslate("SettingsPages", "Language") === "Sprache", "settings title: " + qsTranslate("SettingsPages", "Language"))
        check(qsTranslate("SettingsPages", "The language of Hyperbox.") === "Die Sprache von Hyperbox.", "settings description")
        check(qsTranslate("SettingsPages", "Hyperbox uses the new language after a restart.") === "Hyperbox verwendet die neue Sprache nach einem Neustart.", "settings note")
        check(qsTranslate("SettingsPages", "Restart now") === "Jetzt neu starten", "settings restart")
        // Mailbox names in the mail view proof set.
        check(qsTranslate("Sidebar", "Unified Inbox") === "Alle Posteingänge", "sidebar unified inbox: " + qsTranslate("Sidebar", "Unified Inbox"))
        check(qsTranslate("Sidebar", "Sent") === "Gesendet", "sidebar sent")
        check(qsTranslate("Sidebar", "Drafts") === "Entwürfe", "sidebar drafts")
        check(qsTranslate("Sidebar", "Outbox") === "Postausgang", "sidebar outbox")
        check(qsTranslate("AppShell", "Inbox") === "Posteingang", "app inbox")
        check(qsTranslate("Rail", "Sent") === "Gesendet", "rail sent")
        // A text that is not in the proof set shows English.
        check(qsTranslate("SettingsPages", "General") === "General", "missing translation falls back to English: " + qsTranslate("SettingsPages", "General"))
        check(qsTranslate("Sidebar", "No older mail.") === "No older mail.", "missing sidebar translation")
        // Month and weekday names are German even with the capture's en_GB region.
        const date = new Date(2026, 10, 13, 15, 30)
        check(Format.named("fullDate", date) === "Freitag, 13. November 2026", "German date: " + Format.named("fullDate", date))
        check(Format.shortTime(date) === "15:30", "24-hour clock: " + Format.shortTime(date))
    }
}
