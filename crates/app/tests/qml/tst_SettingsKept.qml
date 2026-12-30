import QtCore
import QtQuick
import Hyperbox
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. A new version brings settings that the file does not have yet:
// what the person chose stays in the file for the next start (KeptSettings.qml). Each value here is
// declared after a key that is missing.
Item {
    id: test
    readonly property bool busy: driver.busy
    readonly property var main: mainWindow.item
    readonly property var chosen: ({
        "appearance/textSize": "larger",
        "appearance/language": "en",
        "reading/markRead": "5",
        "advanced/editorEveryMessage": "true",
        "notifications/closeAction": "quit",
        "calendar/wideViewMode": "month",
        "calendar/compactViewMode": "agenda",
        "window/openAccounts": '{"1":true}'
    })

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }

    Settings { id: saved; location: AppInfo.settingsFile }
    Loader { id: mainWindow; active: false; source: "qrc:/qt/qml/Hyperbox/qml/Main.qml" }
    Component.onCompleted: {
        for (const key in chosen) saved.setValue(key, chosen[key])
        saved.sync()
        mainWindow.active = true
    }
    // Qt writes the missing keys half a second after the load.
    function written(key) { return saved.value(key, null) !== null }

    StepDriver {
        id: driver
        windows: [test.main]
        timeout: 12000
        steps: [
            { what: "the app is up", until: () => test.main?.visible && test.main.mailOpen,
              then: () => test.main.openFromBar("calendar", -1, "", "") },
            { what: "the missing settings are in the file", until: () => ["appearance/font", "advanced/editorCommand",
                  "calendar/openGroups", "window/fullView"].every(test.written),
              then: () => {
                  for (const key in test.chosen)
                      test.check(String(saved.value(key)) === test.chosen[key], key + " stays " + test.chosen[key] + ", got " + saved.value(key))
              } }
        ]
    }
}
