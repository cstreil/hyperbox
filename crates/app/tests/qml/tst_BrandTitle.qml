// env: HYPERBOX_BRAND=Hyprpost
import QtQuick
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. The window's title has the shown name in the mail and in the
// calendar (docs/adr/fork-0004).
Item {
    id: test
    readonly property bool busy: driver.busy

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function named() {
        check(main.title.endsWith(" · Hyprpost"), "the shown name ends the title, got " + main.title)
    }

    Main {
        id: main
        width: 1280
        height: 860
    }

    StepDriver {
        id: driver
        windows: [main]
        timeout: 5000
        steps: [
            { what: "the mail is up", until: () => main.visible && main.mailOpen,
              then: () => {
                  test.named()
                  main.openFromBar("calendar", -1, "", "")
              } },
            { what: "the calendar shows", until: () => main.displayingCalendar && main.title.indexOf("Calendar") >= 0,
              then: () => test.named() }
        ]
    }
}
