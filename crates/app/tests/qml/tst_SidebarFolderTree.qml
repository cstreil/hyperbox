import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. The sidebar's folder tree: each level is further in, two
// folders with one name open apart, a chevron hides the rows under a folder without opening it, a
// group opens and closes with a click anywhere, Left and Right do it with the keyboard, and a
// closed folder tells of unread mail under it.
Item {
    id: test
    readonly property bool busy: driver.busy
    width: 300
    height: 700

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function rows() { return sidebar.entries(sidebar.contentItem).filter(r => r.key !== undefined) }
    function names() { return rows().map(r => r.text).join() }
    function row(folder) { return rows().find(r => r.modelData.folder === folder) ?? null }
    function click(item, x) {
        check(item !== null, "a row to click")
        if (item) events.mouseClick(item, x ?? 60, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    TestEvent { id: events }

    readonly property var folders: [
        ["shared", 0, true, true, -1], ["shared/ana", 1, true, true, -1],
        ["shared/ana/Inbox", 2, false, true, 0], ["shared/ana/Inbox/Bills", 3, false, false, 2],
        ["shared/bob", 1, true, true, -1], ["shared/bob/Inbox", 2, false, false, 0],
        ["Travel", 0, false, false, 0]
    ].map(([folder, depth, group, parent, count]) => ({ key: "", folder: folder, label: folder.split("/").pop(),
        icon: "folder", depth: depth, group: group, parent: parent, count: count }))
    property var opened: []

    Sidebar {
        id: sidebar
        anchors.fill: parent
        selectedAccount: 7
        accounts: [{ id: 7, name: "Work", rows: test.folders }]
        onMailboxActivated: (account, key, folder) => test.opened.push(folder)
        onFolderToggled: (key, open) => {
            const closed = Object.assign({}, closedFolders)
            if (open) delete closed[key]
            else closed[key] = true
            closedFolders = closed
        }
    }

    StepDriver {
        id: driver
        windows: [test.Window.window]
        steps: [
            { what: "the whole tree", until: () => test.names() === "shared,ana,Inbox,Bills,bob,Inbox,Travel",
              then: () => {
                  const pads = ["shared", "shared/ana", "shared/ana/Inbox", "shared/ana/Inbox/Bills"].map(f => test.row(f).leftPadding)
                  check(pads.every((p, i) => i === 0 || p > pads[i - 1]), "each level is further in: " + pads)
                  test.click(test.row("shared/bob/Inbox"))
                  test.click(test.row("shared/ana/Inbox"))
              } },
            { what: "two folders with one name open apart", until: () => test.opened.length === 2,
              then: () => {
                  check(test.opened.join() === "shared/bob/Inbox,shared/ana/Inbox", "got " + test.opened)
                  check(!test.row("shared/ana/Inbox").unread, "an open folder tells of its own mail only")
                  test.click(test.row("shared/ana/Inbox"), test.row("shared/ana/Inbox").width - 16)
              } },
            { what: "a chevron closes the folder", until: () => test.names() === "shared,ana,Inbox,bob,Inbox,Travel",
              then: () => {
                  check(test.opened.length === 2, "the chevron does not open the folder")
                  check(test.row("shared/ana/Inbox").unread, "unread mail under a closed folder shows")
                  test.click(test.row("shared"))
              } },
            { what: "a group closes with a click on it", until: () => test.names() === "shared,Travel",
              then: () => {
                  check(test.opened.length === 2, "a group opens no mail")
                  test.row("shared").forceActiveFocus(Qt.TabFocusReason)
                  events.keyClick(Qt.Key_Right, Qt.NoModifier, -1)
              } },
            { what: "Right opens it, and a folder under it stays closed", until: () => test.names() === "shared,ana,Inbox,bob,Inbox,Travel",
              then: () => {
                  check(test.row("shared").activeFocus, "the focus stays on the row")
                  events.keyClick(Qt.Key_Left, Qt.NoModifier, -1)
              } },
            { what: "Left closes it", until: () => test.names() === "shared,Travel", then: () => {} },
        ]
    }
}
