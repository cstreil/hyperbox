import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. Thread rows dragged to the sidebar on the demo engine, with mouse
// events through the window: a drop on a folder moves the thread; Sent, the mailbox it is in and
// another account take nothing; Esc ends the drag and keeps the selection; a closed folder and a
// closed account open under the pointer; the checked rows go together; a click still opens a row.
Item {
    id: test
    width: 1280
    height: 800
    readonly property bool busy: driver.busy
    readonly property var shell: workspace.shell
    readonly property var list: shell.listPane
    readonly property var work: shell.nav.accounts.find(a => a.name === "Work")
    readonly property var gmail: shell.nav.accounts.find(a => a.name === "Gmail")
    property var ids: []
    property int count: 0

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function find(item, predicate) {
        for (const c of item.children) {
            if (!c.visible) continue
            if (predicate(c)) return c
            const found = find(c, predicate)
            if (found) return found
        }
        return null
    }
    function place(account, key, folder) {
        return find(shell, c => c.place && c.place.account === account && c.place.key === key && c.place.folder === folder)
    }
    function row(index) { return list.listView.itemAtIndex(index) }
    function head(name) { return find(shell, c => c.head && c.toggled !== undefined && c.text === name)?.head ?? null }
    function body(index) { const r = row(index); return r.mapToItem(test, r.width / 2, r.height / 2) }
    function middle(item) { return item.mapToItem(test, item.width / 2, item.height / 2) }
    property point at
    function press(p) {
        events.mouseMove(test, p.x, p.y, -1, Qt.NoButton, Qt.NoModifier)
        events.mousePress(test, p.x, p.y, Qt.LeftButton, Qt.NoModifier, -1)
        at = p
    }
    function moveTo(p) {
        const from = at
        for (let i = 1; i <= 20; ++i)
            events.mouseMove(test, from.x + (p.x - from.x) * i / 20, from.y + (p.y - from.y) * i / 20, -1, Qt.LeftButton, Qt.NoModifier)
        at = p
    }
    function release() { events.mouseRelease(test, at.x, at.y, Qt.LeftButton, Qt.NoModifier, -1) }
    function drag(index, item) {
        check(item !== null, "a place to drag to")
        press(body(index))
        if (item) moveTo(middle(item))
    }
    function inbox() { return shell.scope === work.id && shell.mailbox === "inbox" && shell.folder === "" && shell.localRead && shell.threads.threadCount >= 2 && row(1) !== null }
    readonly property bool known: shell.readerActions.dragged.length > 0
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
              then: () => { Theme.motionScale = 0; shell.go(test.work.id, "inbox", "") } },
            { what: "Work's Inbox", until: () => test.inbox() && test.place(test.work.id, "", "Clients/North") !== null,
              then: () => {
                  ids = [shell.threads.threadId(0)]
                  count = shell.threads.threadCount
                  drag(0, place(work.id, "", "Clients/North"))
                  check(list.rowDrag.dragging && list.rowDrag.card.visible, "the card is on the pointer")
              } },
            { what: "the folder lights up", until: () => test.place(test.work.id, "", "Clients/North").dropTarget,
              then: () => release() },
            { what: "the drop moves the thread", until: () => shell.threads.rowOf(test.ids[0]) < 0 && shell.toast.message === "Moved to Clients/North",
              then: () => {
                  check(!list.rowDrag.dragging && !list.rowDrag.card.visible, "the card is gone")
                  check(shell.threads.threadCount === count - 1, "one thread left the Inbox")
                  shell.go(work.id, "", "Clients/North")
              } },
            { what: "the folder has it", until: () => shell.folder === "Clients/North" && shell.threads.rowOf(test.ids[0]) >= 0,
              then: () => shell.go(test.work.id, "inbox", "") },

            { what: "the Inbox again", until: () => test.inbox(),
              then: () => {
                  count = shell.threads.threadCount
                  drag(0, place(work.id, "sent", ""))
              } },
            { what: "Sent takes nothing", until: () => test.known,
              then: () => {
                  check(!place(work.id, "sent", "").dropTarget, "Sent does not light up")
                  moveTo(middle(place(work.id, "inbox", "")))
                  check(!place(work.id, "inbox", "").dropTarget, "the Inbox has it")
                  moveTo(middle(place(work.id, "sent", "")))
                  release()
                  check(shell.threads.threadCount === count && !list.rowDrag.dragging, "nothing moved")
                  shell.threads.toggleChecked(1)
                  drag(0, place(work.id, "archive", ""))
              } },
            { what: "Archive takes it", until: () => test.place(test.work.id, "archive", "").dropTarget,
              then: () => {
                  events.keyClick(Qt.Key_Escape, Qt.NoModifier, -1)
                  check(!list.rowDrag.dragging && !place(work.id, "archive", "").dropTarget, "Esc ends the drag")
                  release()
                  check(shell.threads.threadCount === count, "a release after Esc moves nothing")
                  check(shell.threads.checkedCount === 1, "Esc keeps the selection")
                  shell.threads.clearChecked()
                  find(shell, c => c.place?.folder === "Clients").expandToggled()
              } },

            { what: "Clients is closed", until: () => test.place(test.work.id, "", "Clients/North") === null,
              then: () => drag(0, place(work.id, "", "Clients")) },
            { what: "it opens under the pointer", until: () => test.place(test.work.id, "", "Clients/North") !== null,
              then: () => { moveTo(body(1)); release() } },

            { what: "a click", until: () => !list.rowDrag.dragging,
              then: () => {
                  ids = [shell.threads.threadId(1)]
                  events.mouseClick(row(1), row(1).width / 2, row(1).height / 2, Qt.LeftButton, Qt.NoModifier, -1)
              } },
            { what: "a click opens a row, then two checked rows", until: () => shell.currentThread === test.ids[0],
              then: () => {
                  ids = [shell.threads.threadId(0), shell.threads.threadId(1)]
                  shell.threads.toggleChecked(0)
                  shell.threads.toggleChecked(1)
              } },
            { what: "one of them pulls both", until: () => shell.threads.checkedCount === 2,
              then: () => {
                  drag(1, place(work.id, "", "Clients/North"))
                  check(find(list.rowDrag.card, c => c.text === "2 threads") !== null, "the card counts them")
              } },
            { what: "the folder takes both", until: () => test.place(test.work.id, "", "Clients/North").dropTarget,
              then: () => release() },
            { what: "both moved", until: () => test.ids.every(id => shell.threads.rowOf(id) < 0) && shell.toast.message === "Moved 2 threads to Clients/North",
              then: () => {
                  check(shell.threads.checkedCount === 0, "no row is checked")
                  shell.go(-1, "inbox", "")
              } },

            { what: "all accounts, a Gmail thread", until: () => shell.scope < 0 && shell.localRead && test.head("Work") !== null && test.gmailRow() >= 0,
              then: () => shell.setOpen(test.work.id, false) },
            { what: "Work's folders are closed", until: () => test.place(test.work.id, "", "Clients/North") === null,
              then: () => drag(gmailRow(), head("Work")) },
            { what: "the account opens under the pointer", until: () => test.known && test.place(test.work.id, "", "Clients/North") !== null,
              then: () => {
                  moveTo(middle(place(work.id, "", "Clients/North")))
                  check(!place(work.id, "", "Clients/North").dropTarget, "another account's folder takes nothing")
                  release()
                  check(!list.rowDrag.dragging, "the drag is over")
              } }
        ]
    }
    function gmailRow() {
        for (let i = 0; i < list.listView.count; i++)
            if (row(i)?.model?.accountId === gmail.id) return i
        return -1
    }
}
