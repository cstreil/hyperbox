import QtCore
import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. The list's defaults and remembered choices, in the real window
// with the demo: a stored Compact stays Compact and a stored group None stays None after a reload,
// a person without a stored choice gets Comfortable rows grouped by date, and the search field
// opens from the header button or the shortcut, keeps its query, and closes on Escape or when an
// empty field loses focus.
Item {
    id: test
    readonly property bool busy: driver.busy
    property var window: null
    readonly property var shell: window ? window.contentItem.children[0].children.find(c => c.item && c.item.compose)?.item ?? null : null
    TestEvent { id: events }

    Settings { id: appearance; location: AppInfo.settingsFile; category: "appearance" }
    Settings { id: viewOptions; location: AppInfo.settingsFile; category: "viewOptions" }
    Component { id: appWindow; Main { width: 1280; height: 800 } }

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (const child of item.children) {
            const hit = find(child, name)
            if (hit) return hit
        }
        return null
    }
    // Effective visibility in the pane: every parent up to the pane is visible and the item has a size.
    function shownIn(item, top) {
        for (let p = item; p !== null && p !== top; p = p.parent) if (!p.visible) return false
        return item.width > 0 && item.height > 0
    }
    function type(text) {
        for (const c of text) events.keyClickChar(c, Qt.NoModifier, -1)
    }
    function close() {
        window.close()
        window.destroy()
    }

    StepDriver {
        id: driver
        windows: test.window ? [test.window] : []
        timeout: 8000
        steps: [
            // Stored choices are written before the app starts.
            { what: "stored compact and group none", then: () => {
                  appearance.setValue("density", "compact")
                  viewOptions.setValue("views", JSON.stringify({ "-1/inbox/": { group: "none", only: [] } }))
                  appearance.sync()
                  viewOptions.sync()
                  test.window = appWindow.createObject(test)
              } },
            { what: "the window loads the stored choices",
              until: () => !!test.shell && test.shell.threads.threadCount === 16 && test.shell.listPane.listView.count === 16,
              then: () => {
                  const pane = test.shell.listPane
                  check(test.shell.density === "compact", "a stored Compact stays Compact, got " + test.shell.density)
                  check(pane.density === "compact" && pane.listView.itemAtIndex(0).height === Theme.rowCompact,
                        "the rows use the stored Compact density")
                  check(!pane.grouped && test.shell.listOptions.group === "none",
                        "a stored group None stays None after reload, got " + test.shell.listOptions.group)
                  check(!pane.searchShown && !shownIn(pane.search, pane), "the search field is not shown at rest")
                  const button = test.find(pane, "searchMailButton")
                  check(button && button.visible, "the search button shows at rest")
                  pane.listView.forceActiveFocus()
              } },
            { what: "the list has the focus", until: () => test.shell.listPane.listView.activeFocus,
              then: () => events.keyClick(Qt.Key_Slash, Qt.NoModifier, -1) },
            { what: "the search shortcut opens the field and focuses it",
              until: () => test.shell.listPane.searchShown && test.shell.listPane.search.input.activeFocus
                      && shownIn(test.shell.listPane.search, test.shell.listPane),
              then: () => test.type("receipt") },
            { what: "the query stays in the visible field",
              until: () => test.shell.listPane.search.text === "receipt" && test.shell.threads.searching && test.shell.threads.threadCount === 1,
              then: () => {
                  const pane = test.shell.listPane
                  check(pane.search.text === "receipt" && pane.searchShown && shownIn(pane.search, pane),
                        "the query is kept and the field stays visible")
                  check(pane.title === "Search", "the list title says Search, got " + pane.title)
                  events.keyClick(Qt.Key_Escape, Qt.NoModifier, -1)
              } },
            { what: "Escape clears the query and closes the field",
              until: () => !test.shell.listPane.searchShown && !test.shell.listPane.search.hasQuery
                      && !test.shell.threads.searching && test.shell.listPane.listView.count === 16,
              then: () => {
                  const pane = test.shell.listPane
                  check(!shownIn(pane.search, pane) && pane.search.text === "", "the field is hidden and empty")
                  check(pane.title === "Unified Inbox", "the list title is back, got " + pane.title)
                  const button = test.find(pane, "searchMailButton")
                  check(button && button.visible, "the search button shows again")
                  events.mouseClick(button, button.width / 2, button.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
              } },
            { what: "the search button opens the field",
              until: () => test.shell.listPane.searchShown && test.shell.listPane.search.input.activeFocus
                      && shownIn(test.shell.listPane.search, test.shell.listPane),
              then: () => events.keyClick(Qt.Key_Escape, Qt.NoModifier, -1) },
            { what: "Escape closes the search popover", until: () => !test.shell.searchAssistant.popover.opened && !test.shell.searchAssistant.popover.visible,
              then: () => events.keyClick(Qt.Key_Escape, Qt.NoModifier, -1) },
            { what: "Escape closes an empty field",
              until: () => !test.shell.listPane.searchShown && !test.shell.listPane.search.input.activeFocus,
              then: () => {
                  const pane = test.shell.listPane
                  const button = test.find(pane, "searchMailButton")
                  events.mouseClick(button, button.width / 2, button.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
              } },
            { what: "the field opens again", until: () => test.shell.listPane.searchShown && test.shell.listPane.search.input.activeFocus
                      && shownIn(test.shell.listPane.search, test.shell.listPane),
              then: () => test.type("receipt") },
            { what: "the query runs again", until: () => test.shell.listPane.search.text === "receipt" && test.shell.threads.threadCount === 1,
              then: () => {
                  const pane = test.shell.listPane
                  pane.search.clearQuery()
                  check(!pane.search.hasQuery && pane.searchShown, "clearing keeps the focused field open")
                  pane.listView.forceActiveFocus()
              } },
            { what: "leaving the empty field closes it",
              until: () => !test.shell.listPane.searchShown && !test.shell.threads.searching,
              then: () => test.close() },
            { what: "the window is gone", until: () => !test.window, then: () => {
                  appearance.setValue("density", undefined)
                  viewOptions.setValue("views", "{}")
                  appearance.sync()
                  viewOptions.sync()
                  test.window = appWindow.createObject(test)
              } },
            { what: "the default view",
              until: () => !!test.shell && test.shell.threads.threadCount === 16 && test.shell.listPane.listView.count === 16
                      && test.shell.listPane.groups.length > 0,
              then: () => {
                  const pane = test.shell.listPane
                  check(test.shell.density === "comfortable" && pane.density === "comfortable",
                        "Comfortable is the default, got " + test.shell.density)
                  check(pane.listView.itemAtIndex(0).height === Theme.rowComfortable, "the rows are Comfortable by default")
                  check(pane.grouped && test.shell.listOptions.group === "date" && pane.groups[0].key === "today",
                        "the default grouping is by date, got " + test.shell.listOptions.group + " " + JSON.stringify(pane.groups))
                  test.close()
              } },
        ]
    }
}
