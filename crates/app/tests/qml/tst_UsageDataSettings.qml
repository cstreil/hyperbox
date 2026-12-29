import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"
import "../../../ui/tests/support/reveal.js" as Scroll

// Run by crates/app/tests/qml.rs. Settings › General on the real window in the demo: the fork
// sends no usage data, so there is no usage data row, switch or list, and Analytics.setEnabled
// changes nothing.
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
    function find(item, text) {
        return findBy(item, c => c.clicked !== undefined && c.title === undefined && (c.text === text || c.Accessible.name === text))
    }
    function click(item) {
        check(item !== null && item !== undefined, "a control to click")
        if (item) Scroll.reveal(item)
        if (item) events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    TestEvent { id: events }

    Main { id: main }

    readonly property var shell: main.contentItem.children[0].children.find(c => c.item && c.item.compose)?.item ?? null
    readonly property var settings: main.contentItem.children[0].children.find(c => c.item && c.item.removeDialog)?.item ?? null
    readonly property var pages: settings?.pages ?? null

    StepDriver {
        id: driver
        windows: [main]
        timeout: 3000
        steps: [
            { what: "the inbox loads", until: () => test.shell !== null && main.visible,
              then: () => test.click(test.find(main.contentItem, "Settings")) },
            { what: "General opens", until: () => test.settings !== null && test.settings.visible && test.settings.section === "General" && test.settings.parent.opacity === 1,
              then: () => {
                  check(!test.findBy(test.pages, c => c.objectName === "usageDataRow"), "no usage data row")
                  check(!test.findBy(test.pages, c => c.objectName === "usageDataSwitch"), "no usage data switch")
                  check(!test.findBy(test.pages, c => c.objectName === "usageDataList"), "no usage data list")
                  check(!Analytics.enabled && !Analytics.sends && !Analytics.blocked, "usage data is off")
                  Analytics.setEnabled(true, "settings")
                  check(!Analytics.enabled, "turning it on changes nothing")
                  check(!test.pages.toast.visible, "no toast")
              } }
        ]
    }
}
