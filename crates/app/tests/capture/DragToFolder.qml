import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"
import "../qml"

// Capture driver for a thread dragged to a folder: the card on the pointer and the folder that takes
// it.
//   hb.py capture crates/app/tests/capture/DragToFolder.qml /tmp/drag-dark.png 1280 800 dark
Item {
    id: test
    width: 1280
    height: 800
    property bool busy: true
    readonly property var shell: workspace.shell
    readonly property var work: shell.nav.accounts.find(a => a.name === "Work")

    function folder() {
        const find = item => {
            for (const c of item.children) {
                if (!c.visible) continue
                if (c.place?.folder === "Clients/North") return c
                const found = find(c)
                if (found) return found
            }
            return null
        }
        return find(shell)
    }
    TestEvent { id: events }

    RailedShell {
        id: workspace
        anchors.fill: parent
        Component.onCompleted: shell.sidebarExpanded = true
    }

    StepDriver {
        steps: [
            { until: () => shell.nav.accounts.length === 3, then: () => shell.go(test.work.id, "inbox", "") },
            { until: () => shell.scope === test.work.id && shell.localRead && shell.listPane.listView.itemAtIndex(0) !== null && test.folder() !== null,
              then: () => {
                  const row = shell.listPane.listView.itemAtIndex(0)
                  const from = row.mapToItem(test, row.width / 2, row.height / 2)
                  const to = test.folder().mapToItem(test, 90, 15)
                  events.mousePress(test, from.x, from.y, Qt.LeftButton, Qt.NoModifier, -1)
                  for (let i = 1; i <= 20; ++i)
                      events.mouseMove(test, from.x + (to.x - from.x) * i / 20, from.y + (to.y - from.y) * i / 20, -1, Qt.LeftButton, Qt.NoModifier)
              } },
            { until: () => test.folder().dropTarget, then: () => settle.start() }
        ]
    }
    Timer { id: settle; interval: 300; onTriggered: test.busy = false }
}
