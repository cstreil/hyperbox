// env: HYPERBOX_BRAND=Hyprpost
// env: HYPERBOX_LANGUAGE=de
import QtQuick

// Run by crates/app/tests/qml.rs. The app's name in the texts (docs/adr/fork-0004): a person reads
// Hyprpost, in a translated text and in one with no translation; a text about the original project
// keeps its name.
Item {
    function check(got, want) { if (got !== want) console.error("FAIL: got " + got + ", want " + want) }
    Component.onCompleted: {
        check(qsTranslate("SettingsPages", "The original Hyperbox project"), "Das ursprüngliche Hyperbox-Projekt")
        check(qsTranslate("SettingsPages", "An opinionated fork of the original Hyperbox"), "Ein eigenwilliger Fork des ursprünglichen Hyperbox")
        check(qsTranslate("UpdateStatus", "Hyperbox is up to date"), "Hyprpost ist auf dem neuesten Stand")
        check(qsTranslate("tst_Brand", "Hyperbox has new texts"), "Hyprpost has new texts")
        check(qsTranslate("tst_Brand", "No name here"), "No name here")
    }
}
