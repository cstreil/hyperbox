import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. Settings › Appearance › After archive, delete or move on the
// demo engine, with real keys and clicks: "Open the next thread" keeps today's behavior, and
// "Open nothing" leaves no row current after the open thread leaves the list (archive, delete,
// move, a removal from another device, a bulk action, the last and the only row): the reader
// shows its empty state, no other thread opens or is marked read, the focus stays in the list,
// J and K open the row at the gap or above it, undo brings the thread back as before, and new
// rows arriving afterwards open nothing.
Item {
    id: test
    readonly property bool busy: driver.busy
    width: 1280
    height: 800
    TestEvent { id: input }
    QtObject { id: fakeWindow; signal closing(var event); function close() {} }
    Component.onCompleted: shell.compose.window = fakeWindow
    AppShell { id: shell; anchors.fill: parent }

    readonly property var view: shell.listPane.listView
    readonly property var threads: shell.threads
    readonly property var actions: shell.readerActions
    property var threadSeen: []
    property var shownSeen: []
    property bool recording: false
    property real gmailAccount: -1
    property real gmailInbox: -1
    property real legalId: -1
    property real movedId: -1
    property real movedRow: -1
    property real archivedId: -1
    property int count: 0
    property var checked: []
    property real openId: -1
    property real externalId: -1
    property real gapId: -1

    Connections {
        target: shell
        function onCurrentThreadChanged() { if (test.recording) test.threadSeen.push(shell.currentThread) }
        function onThreadShownChanged() { if (test.recording) test.shownSeen.push(shell.threadShown) }
    }

    function check(ok, what) { if (!ok) console.error("FAIL: " + what) }
    function find(item, predicate) {
        if (!item) return null
        if (predicate(item)) return item
        for (const c of item.children) {
            const f = find(c, predicate)
            if (f) return f
        }
        return null
    }
    function row(i) { return view.itemAtIndex(i) }
    function key(k, mods = Qt.NoModifier) { input.keyClick(k, mods, -1) }
    function click(item, mods = Qt.NoModifier) {
        check(!!item, "a control to click")
        if (item) input.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, mods, -1)
    }
    function type(text) { for (const c of text) input.keyClickChar(c, Qt.NoModifier, -1) }
    function archiveButton() { return find(shell.actionBar.contentItem, c => c.clicked !== undefined && c.text === "Archive") }
    function onlyHint(list, allowed) { return list.every(x => allowed.includes(x)) }
    function clearRecord() { test.threadSeen = []; test.shownSeen = []; test.recording = true }
    function stopRecord() { test.recording = false }
    function gmailRow() {
        for (let i = 0; i < view.count; i++) if (row(i)?.model?.accountId === test.gmailAccount) return i
        return -1
    }
    function focusList() { view.forceActiveFocus() }
    function emptyReader() { return shell.currentThread === -1 && shell.threadShown === -1 && shell.thread === null }

    StepDriver {
        id: driver
        timeout: 6000
        steps: [
            { what: "the list loads with the newest thread open",
              until: () => view.count === 16 && shell.thread !== null && shell.currentThread >= 0,
              then: () => {
                  test.gmailAccount = shell.accounts.find(a => a.name === "Gmail").id
                  test.focusList()
                  test.archivedId = threads.threadId(0)
                  test.clearRecord()
                  key(Qt.Key_E)
              } },
            // Default "Open the next thread": today's behavior.
            { what: "with next, archive opens the thread that takes the removed one's place",
              until: () => threads.rowOf(test.archivedId) < 0 && view.currentIndex === 0
                      && shell.currentThread === threads.threadId(0) && shell.thread !== null,
              then: () => {
                  check(shell.currentThread !== test.archivedId, "the archived thread is not open")
                  check(view.currentItem !== null && view.activeFocus, "a row is current and the focus stays in the list")
                  test.stopRecord()
                  key(Qt.Key_Z)
              } },
            { what: "Z brings the archived thread back and opens it",
              until: () => threads.rowOf(test.archivedId) >= 0 && shell.currentThread === test.archivedId && shell.thread !== null,
              then: () => { shell.toast.dismiss() } },
            { what: "the toast is gone", until: () => !shell.toast.visible,
              then: () => { shell.afterRemoval = "none"; test.focusList() } },

            // "Open nothing": archive.
            { what: "archive with none leaves no row current",
              then: () => {
                  test.archivedId = threads.threadId(0)
                  test.nextUnread = row(1)?.unread
                  test.clearRecord()
                  key(Qt.Key_E)
              } },
            { what: "the removed thread leaves, the reader is empty and the focus stays in the list",
              until: () => threads.rowOf(test.archivedId) < 0 && view.currentIndex === -1
                      && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1,
              then: () => {
                  check(onlyHint(test.threadSeen, [-1]), "no other thread became current: " + test.threadSeen)
                  check(onlyHint(test.shownSeen, [-1, test.archivedId]), "no next thread became shown: " + test.shownSeen)
                  check(view.currentItem === null && shell.keepNoThread && shell.listPane.gapCursor, "no row is current")
                  check(emptyReader() && view.activeFocus, "the reader is empty and the focus stays in the list")
                  test.stopRecord()
                  test.count = threads.threadCount
                  key(Qt.Key_Return)
                  key(Qt.Key_E)
                  key(Qt.Key_Delete)
                  key(Qt.Key_V)
                  key(Qt.Key_U)
              } },
            { what: "Enter and action shortcuts do nothing while no row is current",
              until: () => driver.waited > 700,
              then: () => {
                  check(threads.threadCount === test.count && view.currentIndex === -1 && view.currentItem === null, "nothing opened or changed")
                  check(shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1, "the reader stays empty")
                  check(!actions.picker.visible && !actions.menu.visible && !shell.compose.sheet.visible && !shell.summaryPane.visible, "no menu or sheet opened")
                  check(row(0)?.unread === test.nextUnread && test.nextUnread === true, "no thread was marked read")
                  check(view.activeFocus, "the focus stays in the list")
                  key(Qt.Key_J)
              } },
            { what: "J opens the thread that took the removed one's place",
              until: () => view.currentIndex === 0 && shell.thread !== null && shell.currentThread === threads.threadId(0)
                      && shell.threadShown === shell.currentThread,
              then: () => {
                  check(!shell.keepNoThread && view.currentItem !== null, "a row is current again")
                  shell.toast.dismiss()
              } },
            { what: "toast gone after archive", until: () => !shell.toast.visible,
              then: () => {
                  // A middle row, scrolled a little: the list must not jump.
                  view.contentY = 80
                  click(row(2))
              } },

            // "Open nothing": delete, the row above with K, undo.
            { what: "row 2 opens", until: () => shell.currentThread === threads.threadId(2) && shell.thread !== null,
              then: () => {
                  test.openId = shell.currentThread
                  test.count = view.count
                  test.scrollBefore = view.contentY
                  test.clearRecord()
                  key(Qt.Key_Delete)
              } },
            { what: "Delete leaves no row current",
              until: () => threads.rowOf(test.openId) < 0 && view.currentIndex === -1
                      && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1,
              then: () => {
                  check(onlyHint(test.threadSeen, [-1]), "delete: no other current " + test.threadSeen)
                  check(onlyHint(test.shownSeen, [-1, test.openId]), "delete: no next shown " + test.shownSeen)
                  check(view.currentItem === null && emptyReader() && shell.keepNoThread && shell.cursorGap === 2, "delete empty state")
                  check(view.activeFocus && view.contentY === test.scrollBefore, "the focus stays in the list and the list does not jump")
                  test.stopRecord()
                  key(Qt.Key_K)
              } },
            { what: "K opens the row above",
              until: () => view.currentIndex === 1 && shell.currentThread === threads.threadId(1) && shell.thread !== null,
              then: () => {
                  check(!shell.keepNoThread, "a row is current again")
                  key(Qt.Key_Z)
              } },
            { what: "Z brings the deleted thread back and opens it",
              until: () => threads.rowOf(test.openId) >= 0 && shell.currentThread === test.openId && shell.thread !== null,
              then: () => { shell.toast.dismiss() } },
            { what: "toast gone after delete", until: () => !shell.toast.visible,
              then: () => {
                  const i = test.gmailRow()
                  check(i >= 0, "a Gmail row")
                  test.movedRow = i
                  click(row(i))
              } },

            // "Open nothing": move to a folder, then Down opens the replacement.
            { what: "a Gmail thread opens", until: () => shell.thread !== null && actions.current?.id === shell.currentThread && actions.current.inboxId > 0,
              then: () => {
                  test.movedId = shell.currentThread
                  test.gmailInbox = actions.current.inboxId
                  test.movedRow = view.currentIndex
                  test.clearRecord()
                  key(Qt.Key_V)
              } },
            { what: "the move picker lists the folders", until: () => actions.picker.visible && actions.picker.items.length > 0,
              then: () => {
                  const legal = actions.picker.items.find(f => f.label === "Legal")
                  check(!!legal, "the Legal folder")
                  test.legalId = legal.folderId
                  for (const c of "Legal") input.keyClickChar(c, Qt.NoModifier, -1)
              } },
            { what: "the picker has Legal", until: () => actions.picker.items.some(f => f.folderId === test.legalId),
              then: () => key(Qt.Key_Return) },
            { what: "Move leaves no row current",
              until: () => threads.rowOf(test.movedId) < 0 && view.currentIndex === -1
                      && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1 && shell.keepNoThread,
              then: () => {
                  check(onlyHint(test.threadSeen, [-1]), "move: no other current " + test.threadSeen)
                  check(onlyHint(test.shownSeen, [-1, test.movedId]), "move: no next shown " + test.shownSeen)
                  check(view.currentItem === null && emptyReader() && view.activeFocus, "move empty state and focus")
                  test.stopRecord()
                  if (shell.toast.visible) shell.toast.dismiss()
              } },
            { what: "toast gone after move", until: () => !shell.toast.visible,
              then: () => key(Qt.Key_Down) },
            { what: "Down opens the thread that took the moved one's place",
              until: () => view.currentIndex === test.movedRow && shell.currentThread === threads.threadId(test.movedRow) && shell.thread !== null,
              then: () => {
                  check(!shell.keepNoThread, "Down clears the no thread state")
              } },

            // "Open nothing": several checked rows, including the open thread.
            { what: "the open row is checked", then: () => {
                  test.focusList()
                  key(Qt.Key_X)
              } },
            { what: "the open row and another one are checked",
              until: () => threads.checkedCount === 1 && shell.summaryPane.visible,
              then: () => click(row(view.currentIndex + 1), Qt.ControlModifier) },
            { what: "two checked rows", until: () => threads.checkedCount === 2,
              then: () => {
                  test.checked = JSON.parse(threads.selectionJson).ids
                  test.clearRecord()
                  click(test.archiveButton())
              } },
            { what: "bulk archive with the open thread leaves no row current",
              until: () => threads.checkedCount === 0 && shell.removal === null && test.checked.every(id => threads.rowOf(id) < 0)
                      && view.currentIndex === -1 && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1,
              then: () => {
                  check(onlyHint(test.threadSeen, [-1]), "bulk open: no other current " + test.threadSeen)
                  check(onlyHint(test.shownSeen, [-1]), "bulk open: no next shown " + test.shownSeen)
                  check(view.currentItem === null && emptyReader() && shell.keepNoThread && view.activeFocus, "bulk open empty state")
                  test.stopRecord()
                  key(Qt.Key_Z)
              } },
            { what: "undo brings both archived threads back and opens one",
              until: () => test.checked.every(id => threads.rowOf(id) >= 0) && shell.currentThread === test.checked[0] && shell.thread !== null,
              then: () => { shell.toast.dismiss() } },
            { what: "toast gone after bulk undo",
              until: () => !shell.toast.visible && shell.thread !== null && view.currentIndex >= 0,
              then: () => {
                  test.openId = shell.currentThread
                  click(row(view.currentIndex + 1), Qt.ControlModifier)
              } },

            // "Open nothing": several checked rows, none the open thread.
            { what: "row below the open one is checked", until: () => threads.checkedCount === 1,
              then: () => click(row(view.currentIndex + 2), Qt.ControlModifier) },
            { what: "two rows not including the open one are checked", until: () => threads.checkedCount === 2,
              then: () => {
                  check(shell.currentThread === test.openId, "the open thread stays while rows are checked")
                  test.checked = JSON.parse(threads.selectionJson).ids
                  click(test.archiveButton())
              } },
            { what: "bulk archive without the open thread keeps it open",
              until: () => threads.checkedCount === 0 && shell.removal === null && test.checked.every(id => threads.rowOf(id) < 0)
                      && shell.currentThread === test.openId && shell.thread !== null && !shell.keepNoThread,
              then: () => {
                  check(view.currentIndex === threads.rowOf(test.openId), "the cursor stays on the open thread")
                  check(shell.threadShown === test.openId, "the reader keeps the thread")
                  key(Qt.Key_Z)
              } },
            { what: "undo brings the two back", until: () => test.checked.every(id => threads.rowOf(id) >= 0),
              then: () => { shell.toast.dismiss() } },
            { what: "toast gone after second bulk undo",
              until: () => !shell.toast.visible && shell.thread !== null },

            // "Open nothing": a thread removed from outside, then a row arriving (new mail).
            { what: "the opened thread is ready for an outside removal",
              until: () => actions.current?.id === shell.currentThread && actions.current.inboxId > 0,
              then: () => {
                  check(shell.accounts.find(a => a.id === actions.current.accountId)?.name === "Gmail", "a Gmail thread")
                  test.externalId = shell.currentThread
                  test.gmailInbox = actions.current.inboxId
                  test.clearRecord()
                  MailService.moveThread(test.externalId, test.legalId, test.gmailInbox)
              } },
            { what: "the outside removal leaves no row current",
              until: () => threads.rowOf(test.externalId) < 0 && view.currentIndex === -1
                      && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1 && shell.keepNoThread,
              then: () => {
                  check(onlyHint(test.threadSeen, [-1]), "outside: no other current " + test.threadSeen)
                  check(onlyHint(test.shownSeen, [-1, test.externalId]), "outside: no next shown " + test.shownSeen)
                  check(view.currentItem === null && emptyReader() && view.activeFocus, "outside empty state and focus")
                  test.clearRecord()
                  test.gapId = threads.threadId(shell.cursorGap)
                  // The thread comes back while nothing is current: a sync or new mail inserts a row.
                  MailService.moveThread(test.externalId, test.gmailInbox, test.legalId)
              } },
            { what: "a row arriving afterwards opens nothing",
              until: () => threads.rowOf(test.externalId) >= 0 && driver.waited > 700,
              then: () => {
                  check(view.currentIndex === -1 && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1, "the new row is not open")
                  check(view.currentItem === null && shell.keepNoThread, "still no current row")
                  check(onlyHint(test.threadSeen, [-1]), "insert: no other current " + test.threadSeen)
                  check(onlyHint(test.shownSeen, [-1]), "insert: no next shown " + test.shownSeen)
                  test.stopRecord()
                  check(test.gapId >= 0 && threads.threadId(shell.cursorGap) === test.gapId, "J still opens the same thread after an insert")
                  MailService.moveThread(test.externalId, test.legalId, test.gmailInbox)
              } },
            { what: "a row above the gap leaves", until: () => threads.rowOf(test.externalId) < 0,
              then: () => {
                  check(threads.threadId(shell.cursorGap) === test.gapId && shell.currentThread === -1, "J still opens the same thread after a removal")
                  MailService.moveThread(test.externalId, test.gmailInbox, test.legalId)
              } },
            { what: "the row is back above the gap", until: () => threads.rowOf(test.externalId) >= 0,
              then: () => { if (shell.toast.visible) shell.toast.dismiss() } },
            { what: "toast gone after outside moves", until: () => !shell.toast.visible,
              then: () => {
                  test.clickRow = threads.rowOf(test.externalId)
                  check(test.clickRow >= 0, "the new row is in the list")
                  view.positionViewAtIndex(test.clickRow, ListView.Contain)
              } },
            { what: "a click opens the new row while nothing is current",
              until: () => {
                  const item = row(test.clickRow)
                  const y = item ? item.mapToItem(view, 0, 0).y : -1
                  return item !== null && y >= 0 && y + item.height <= view.height
              }, then: () => click(row(test.clickRow)) },
            { what: "the clicked row opens and has the focus",
              until: () => shell.thread !== null && shell.currentThread === test.externalId && !shell.keepNoThread,
              then: () => {
                  check(view.currentIndex === test.clickRow && view.activeFocus, "the clicked row is current and the list has the focus")
                  // The last row of the list.
                  test.count = view.count
                  test.lastId = threads.threadId(test.count - 1)
                  test.aboveId = threads.threadId(test.count - 2)
                  view.positionViewAtIndex(test.count - 1, ListView.Contain)
              } },
            { what: "the last row shows", until: () => {
                  const item = row(test.count - 1)
                  const y = item ? item.mapToItem(view, 0, 0).y : -1
                  return item !== null && y >= 0 && y + item.height <= view.height
              }, then: () => click(row(test.count - 1)) },
            { what: "the last row opens", until: () => shell.thread !== null && shell.currentThread === test.lastId,
              then: () => {
                  test.clearRecord()
                  key(Qt.Key_Delete)
              } },
            { what: "deleting the last row leaves no row current",
              until: () => threads.rowOf(test.lastId) < 0 && view.count === test.count - 1
                      && view.currentIndex === -1 && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1,
              then: () => {
                  check(onlyHint(test.threadSeen, [-1]), "last row: no other current " + test.threadSeen)
                  check(onlyHint(test.shownSeen, [-1, test.lastId]), "last row: no next shown " + test.shownSeen)
                  check(view.currentItem === null && emptyReader() && shell.keepNoThread && shell.cursorGap === test.count - 1, "last row empty state")
                  test.stopRecord()
                  key(Qt.Key_Up)
              } },
            { what: "Up opens the row above the last row",
              until: () => view.currentIndex === test.count - 2 && shell.currentThread === test.aboveId && shell.thread !== null,
              then: () => key(Qt.Key_Z) },
            { what: "undo brings the last row back and opens it",
              until: () => threads.rowOf(test.lastId) >= 0 && shell.currentThread === test.lastId && shell.thread !== null,
              then: () => { shell.toast.dismiss() } },
            { what: "toast gone before full view", until: () => !shell.toast.visible,
              then: () => {
                  // Full view: archive goes back to the list, and the cursor still follows the setting.
                  test.count = view.count
                  click(test.find(shell.readerPane.toolbar, c => c.clicked !== undefined && c.text === "Full view"))
              } },
            { what: "Full view shows the open thread",
              until: () => shell.fullView && shell.page === 2 && shell.readerPane.visible && !shell.listPane.visible,
              then: () => {
                  check(shell.fullView && shell.page === 2 && shell.readerPane.visible && !shell.listPane.visible, "the thread page shows")
                  test.clearRecord()
                  key(Qt.Key_E)
              } },
            { what: "archive in Full view goes back to the list with no row current",
              until: () => shell.page === 1 && shell.listPane.visible && threads.rowOf(test.lastId) < 0
                      && view.currentIndex === -1 && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1,
              then: () => {
                  check(!shell.readerPane.visible && shell.keepNoThread && view.activeFocus, "the list page shows, empty reader, focus in list")
                  check(onlyHint(test.threadSeen, [-1]), "full view: no other current " + test.threadSeen)
                  test.stopRecord()
                  key(Qt.Key_K)
              } },
            { what: "K moves the cursor to the row above without opening the reader",
              until: () => view.currentIndex === view.count - 1 && shell.page === 1 && shell.listPane.visible,
              then: () => key(Qt.Key_Return) },
            { what: "Enter opens the cursor's thread in Full view",
              until: () => shell.page === 2 && shell.readerPane.visible && shell.thread !== null
                      && shell.currentThread === threads.threadId(view.count - 1),
              then: () => {
                  key(Qt.Key_Escape)
              } },
            { what: "Esc goes back to the list in Full view", until: () => shell.page === 1 && shell.listPane.visible,
              then: () => key(Qt.Key_F8, Qt.ShiftModifier) },
            { what: "Shift F8 exits Full view", until: () => !shell.fullView && shell.listPane.visible && shell.readerPane.visible,
              then: () => { if (shell.toast.visible) shell.toast.dismiss() } },
            { what: "toast gone before search", until: () => !shell.toast.visible,
              then: () => {
                  // One row only: a search with one result, deleted.
                  shell.listPane.listView.forceActiveFocus()
                  key(Qt.Key_Slash)
              } },
            { what: "the search field opens", until: () => shell.listPane.search.input.activeFocus,
              then: () => test.type("receipt") },
            { what: "one search result shows", until: () => threads.searching && threads.threadCount === 1 && view.count === 1 && row(0) !== null,
              then: () => click(row(0)) },
            { what: "the search result opens", until: () => shell.thread !== null && shell.currentThread === threads.threadId(0),
              then: () => {
                  test.openId = shell.currentThread
                  test.clearRecord()
                  key(Qt.Key_Delete)
              } },
            { what: "deleting the only row leaves no row current",
              until: () => threads.rowOf(test.openId) < 0 && threads.threadCount === 0 && view.count === 0
                      && view.currentIndex === -1 && shell.currentThread === -1 && shell.thread === null && shell.threadShown === -1,
              then: () => {
                  check(onlyHint(test.threadSeen, [-1]), "only row: no other current " + test.threadSeen)
                  check(onlyHint(test.shownSeen, [-1, test.openId]), "only row: no next shown " + test.shownSeen)
                  check(view.currentItem === null && emptyReader() && shell.keepNoThread && view.activeFocus, "only row empty state and focus")
                  test.stopRecord()
                  if (shell.toast.visible) shell.toast.dismiss()
              } },
            { what: "all closed", until: () => !shell.toast.visible,
              then: () => shell.go(-1, "archive", "") },
            { what: "another mailbox still opens its newest thread", until: () => shell.mailbox === "archive"
                      && shell.thread !== null && shell.currentThread >= 0 && !shell.keepNoThread && view.currentIndex >= 0 }
        ]
    }
    property double scrollBefore: 0
    property double lastId: -1
    property double aboveId: -1
    property bool nextUnread: false
    property int clickRow: -1
}
