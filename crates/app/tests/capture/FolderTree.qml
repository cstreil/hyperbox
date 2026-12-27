import QtQuick
import QtQuick.Layouts
import Hyperbox.Ui

// Capture driver for the sidebar's folder tree: one account, and the same folders under two
// accounts in the "All accounts" panel. "Travel" is closed over unread mail, "Archive" is a level
// that holds no mail.
//   hb.py capture crates/app/tests/capture/FolderTree.qml /tmp/folder-tree-dark.png 640 800 dark
Rectangle {
    id: test
    property bool busy: true
    width: 640
    height: 800
    color: Theme.canvas

    readonly property var rows: [
        ["Archive", 0, true, true, -1], ["Archive/2025", 1, false, false, 0],
        ["Clients", 0, false, true, 0], ["Clients/North", 1, false, true, 3],
        ["Clients/North/Invoices", 2, false, true, 0], ["Clients/North/Invoices/2026", 3, false, true, 0],
        ["Clients/North/Invoices/2026/A very long folder name", 4, false, false, 0],
        ["Clients/South", 1, false, true, 0], ["Clients/South/Invoices", 2, false, false, 0],
        ["Receipts", 0, false, false, 0],
        ["Travel", 0, false, true, 0], ["Travel/2026", 1, false, false, 2]
    ].map(([folder, depth, group, parent, count]) => ({ key: "", folder: folder, label: folder.split("/").pop(),
        icon: "folder", depth: depth, group: group, parent: parent, count: count }))
    function account(id, name) {
        return { id: id, tone: id, name: name, address: name.toLowerCase() + "@example.com", open: true,
                 rows: [{ key: "inbox", folder: "", label: "Inbox", icon: "inbox", depth: 0, count: 0 }].concat(rows) }
    }

    RowLayout {
        anchors.fill: parent
        spacing: Theme.space6
        Sidebar {
            selectedAccount: 1
            selectedFolder: "Clients/North/Invoices"
            accounts: [test.account(1, "Work")]
            closedFolders: ({ "1:travel": true })
        }
        Sidebar {
            accounts: [test.account(1, "Work"), test.account(2, "Home")]
            closedFolders: ({ "1:travel": true, "2:clients": true })
        }
        Item { Layout.fillWidth: true }
    }
    Timer { running: true; interval: 600; onTriggered: test.busy = false }
}
