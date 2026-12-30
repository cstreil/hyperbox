import QtQuick
import QtQuick.Templates as T
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"
import "../../../ui/tests/support/reveal.js" as Scroll

// Run by crates/app/tests/qml.rs. The widget in Omarchy's bar (docs/adr/fork-0003), on the real
// window in the demo: what the person chose in the widget opens in the app, and the switch in
// Settings › General asks for the widget. A stand-in answers as the bar, so no test changes a bar.
Item {
    id: test
    readonly property bool busy: driver.busy

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }

    Main {
        id: main
        width: 1280
        height: 860
        openUrl: url => test.links.push(String(url))
    }
    Item { id: probe; parent: main.contentItem; readonly property var overlay: T.Overlay.overlay }
    TestEvent { id: events }

    property var links: []
    property var asked: []
    QtObject {
        id: bar
        property bool supported: false
        property bool placed: false
        property bool busy: false
        property bool failed: false
        function refresh() {}
        function place(on) { test.asked.push(on); busy = true }
    }

    function findIn(item, match) {
        if (!item || !item.visible) return null
        if (match(item)) return item
        for (const child of item.children ?? []) {
            const hit = findIn(child, match)
            if (hit) return hit
        }
        return null
    }
    function named(name) { return findIn(main.contentItem, i => i.objectName === name) }

    StepDriver {
        id: driver
        windows: [main]
        timeout: 5000
        steps: [
            { what: "the app is up", until: () => main.visible && main.mailOpen,
              then: () => {
                  check(!OmarchyBar.supported, "a test has no bar to change")
                  main.openFromBar("join", -1, "7", "https://meet.example.com/a")
                  check(test.links.join() === "https://meet.example.com/a", "Join opens the link, got " + test.links)
                  main.openFromBar("event", -1, "7", "2026-11-10")
              } },
            { what: "an event opens in the calendar", until: () => main.displayingCalendar,
              then: () => main.openFromBar("mail", -1, "", "") },
            { what: "Mail shows the mail in place of the calendar", until: () => !main.displayingCalendar,
              then: () => main.openSettingsSection(qsTr("General")) },
            { what: "the settings are open", until: () => main.settingsOpen,
              then: () => main.openFromBar("mail", -1, "", "") },
            { what: "Mail closes the settings", until: () => !main.settingsOpen && !main.displayingCalendar,
              then: () => main.openFromBar("calendar", -1, "", "") },
            { what: "the calendar is back", until: () => main.displayingCalendar,
              then: () => main.openFromBar("thread", 999, "11", "") },
            { what: "a thread of no account stays out", until: () => true,
              then: () => {
                  check(main.displayingCalendar, "the calendar stays")
                  main.openFromBar("thread", 2, "11", "")
              } },
            { what: "a thread opens in the mail", until: () => !main.displayingCalendar,
              then: () => main.openSettingsSection(qsTr("General")) },
            { what: "General shows", until: () => !!test.named("languageSelect"),
              then: () => {
                  check(!test.named("omarchyBarSwitch"), "no switch on a desktop with no such bar")
                  const pages = test.findIn(main.contentItem, i => i.bar === OmarchyBar)
                  check(!!pages, "the settings pages")
                  bar.supported = true
                  pages.bar = bar
              } },
            { what: "the switch shows", until: () => !!test.named("omarchyBarSwitch"),
              then: () => {
                  const item = test.named("omarchyBarSwitch")
                  check(!item.checked, "off")
                  Scroll.reveal(item)
                  events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
                  check(test.asked.join() === "true", "the switch asks once, got " + test.asked)
                  check(!item.enabled, "no second change while one runs")
                  // The bar refused it.
                  bar.failed = true
                  bar.busy = false
              } },
            { what: "the switch shows the bar again", until: () => test.named("omarchyBarSwitch")?.enabled,
              then: () => check(!test.named("omarchyBarSwitch").checked, "a change that failed leaves it off") }
        ]
    }
}
