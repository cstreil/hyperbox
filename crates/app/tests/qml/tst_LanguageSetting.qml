import QtCore
import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. Settings › General: the Language row has System (default),
// English and Deutsch in their own names; a change keeps the running language and shows the calm
// restart note; an unknown stored value shows System.
Item {
    id: test
    readonly property bool busy: driver.busy

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function findBy(item, match) {
        for (const c of item.children) {
            if (c.visible && match(c)) return c
            const found = findBy(c, match)
            if (found) return found
        }
        return null
    }
    function named(item, name) { return findBy(item, c => c.objectName === name) }
    function find(item, text) {
        return findBy(item, c => c.clicked !== undefined && c.title === undefined && (c.text === text || c.Accessible.name === text))
    }

    TestEvent { id: events }
    Settings { id: look; location: AppInfo.settingsFile; category: "appearance" }
    Main { id: main }
    readonly property var shell: main.contentItem.children[0].children.find(c => c.item && c.item.compose)?.item ?? null
    readonly property var settings: main.contentItem.children[0].children.find(c => c.item && c.item.removeDialog)?.item ?? null
    readonly property var pages: settings?.pages ?? null

    StepDriver {
        id: driver
        windows: [main]
        timeout: 5000
        steps: [
            { what: "the inbox loads", until: () => test.shell !== null && main.visible && JSON.parse(MailService.accountsJson).length > 0,
              then: () => main.openSettingsSection("General") },
            { what: "General shows the Language row", until: () => test.settings !== null && test.settings.visible
                  && test.pages.section === "General" && !test.pages.stack.busy && !!test.named(test.pages, "languageSelect"),
              then: () => {
                  const select = test.named(test.pages, "languageSelect")
                  check(Language.name === "en", "capture default language is English, got " + Language.name)
                  check(Format.language === "en", "Format follows the installed language, got " + Format.language)
                  check(select.value === "system", "System is the default, got " + select.value)
                  const labels = select.options.map(o => o.label)
                  check(labels.join() === "System,English,Deutsch", "each language in its own name, got " + labels)
                  const row = test.named(test.pages, "languageRow")
                  check(row.note === "", "no restart note before a change")
                  const restart = test.named(test.pages, "languageRestart")
                  check(restart === null || !restart.visible, "no restart button without a restart path")
                  events.mouseClick(select.trigger, select.trigger.width / 2, select.trigger.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
              } },
            { what: "the choice list opens", until: () => test.named(test.pages, "languageSelect").list?.opened,
              then: () => {
                  const list = test.named(test.pages, "languageSelect").list
                  const option = test.find(list.contentItem, "Deutsch")
                  check(!!option, "Deutsch is in the list")
                  events.mouseClick(option, option.width / 2, option.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
              } },
            { what: "Deutsch is stored and the restart note shows",
              until: () => test.settings.appearance.language === "de" && look.value("language", "") === "de"
                  && !test.named(test.pages, "languageSelect").list.visible,
              then: () => {
                  check(test.named(test.pages, "languageSelect").value === "de", "the choice shows Deutsch")
                  const row = test.named(test.pages, "languageRow")
                  check(row.note === qsTr("Hyperbox uses the new language after a restart."), "the calm restart note: " + row.note)
                  check(Language.name === "en" && Format.language === "en", "the running language does not change before a restart")
                  // Put the choice back; the note goes.
                  test.settings.appearance.language = "system"
              } },
            { what: "System hides the note", until: () => test.named(test.pages, "languageRow").note === "",
              then: () => {
                  check(test.named(test.pages, "languageSelect").value === "system", "System shows again")
                  // An unknown stored value means System.
                  test.settings.appearance.language = "fr"
                  check(test.named(test.pages, "languageSelect").value === "system", "an unknown stored value is System")
                  test.settings.appearance.language = "system"
              } }
        ]
    }
}
