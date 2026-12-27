import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. A folder under a closed one, in the mail screen: opening it from
// elsewhere (the palette) opens its parent, and a parent that you close over it stays closed and
// stands for it.
Item {
    id: test
    width: 1280
    height: 800
    readonly property bool busy: driver.busy
    readonly property var shell: workspace.shell
    readonly property var work: shell.nav.accounts.find(a => a.name === "Work")

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function row(folder) {
        const find = item => {
            for (const c of item.children) {
                if (!c.visible) continue
                if (c.modelData?.folder === folder && c.expandable !== undefined) return c
                const found = find(c)
                if (found) return found
            }
            return null
        }
        return find(shell)
    }
    function clickChevron(folder) {
        const item = row(folder)
        check(item !== null, "a row " + folder)
        if (item) events.mouseClick(item, item.width - 16, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    TestEvent { id: events }

    RailedShell {
        id: workspace
        anchors.fill: parent
        Component.onCompleted: { shell.sidebarExpanded = true; shell.openAccounts = {} }
    }

    StepDriver {
        id: driver
        timeout: 4000
        steps: [
            { what: "the accounts", until: () => shell.nav.accounts.length === 3,
              then: () => shell.go(test.work.id, "inbox", "") },
            { what: "Work's folders", until: () => test.row("Clients/North") !== null,
              then: () => test.clickChevron("Clients") },
            { what: "Clients closes", until: () => test.row("Clients/North") === null,
              then: () => {
                  check(shell.folder === "", "the chevron opens no folder")
                  check(!test.row("Clients").scope, "Clients stands for nothing: the Inbox is on screen")
                  shell.go(test.work.id, "", "Clients/North")
              } },
            { what: "opening North opens Clients", until: () => test.row("Clients/North")?.current === true,
              then: () => test.clickChevron("Clients") },
            { what: "Clients closes over North", until: () => test.row("Clients/North") === null,
              then: () => {
                  check(shell.folder === "Clients/North", "North stays on screen, got " + shell.folder)
                  check(test.row("Clients").scope && test.row("Clients").tabStop, "Clients stands for North")
                  check(!test.row("Clients").current, "Clients is not the folder on screen")
              } }
        ]
    }
}
