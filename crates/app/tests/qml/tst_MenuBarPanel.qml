import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. The panel under the menu bar item (docs/adr/fork-0005): what the
// feed sends shows, and each choice asks the feed for it and closes the panel.
Item {
    id: test
    width: 360; height: 700
    readonly property bool busy: driver.busy
    property var asked: []
    property int dismissed: 0

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }

    readonly property double noon: new Date(2026, 11, 29, 12, 0).getTime()
    function event(id, title, minutes, more) {
        return Object.assign({ id: id, title: title, allDay: false, start: noon + minutes * 60000,
            end: noon + (minutes + 60) * 60000, date: "2026-12-29", place: "", join: false, color: "#00aa88" }, more)
    }
    function thread(id, from) {
        return { id: id, account: 2, color: "#3366ff", from: from, subject: id === 12 ? "" : "Subject " + id, date: noon - id * 60000 }
    }
    readonly property var full: ({
        ahead: noon - Date.now(), accounts: 2, unread: 7, fresh: true, calendars: true, more: 2, tomorrow: null,
        threads: [thread(11, "Lina Haddad"), thread(12, "Omar Farouk")],
        today: [event(20, "Holiday", 0, { allDay: true }), event(21, "Review", 25, { join: true, place: "Room 2" }),
                event(22, "", 200, {})]
    })

    MenuBarPanel {
        id: panel
        width: implicitWidth
        height: Math.min(implicitHeight, 640)
        onAsked: request => test.asked.push(test.text(request))
        onDismissed: test.dismissed++
    }
    TestEvent { id: events }

    function find(item, name, all = []) {
        if (!item.visible) return all
        if (item.objectName === name) all.push(item)
        for (const child of item.children) find(child, name, all)
        return all
    }
    function key(code, modifiers = Qt.NoModifier) { events.keyClick(code, modifiers, -1) }
    function click(item) { events.mouseClick(item, 12, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1) }
    // The order of the keys does not matter.
    function text(request) { return Object.keys(request).sort().map(k => k + "=" + request[k]).join(" ") }
    function took(request, what) {
        check(asked.length === 1 && asked[0] === text(request) && dismissed === 1,
              what + ": got " + asked + ", closed " + dismissed)
        asked = []
        dismissed = 0
    }

    StepDriver {
        id: driver
        steps: [
            { what: "before the first line", then: () => {
                  check(find(panel, "panelOpen").length === 1, "Open shows")
                  check(find(panel, "panelCompose").length === 0, "no New Message before the feed")
                  panel.line = JSON.stringify({ setup: true })
              } },
            { what: "with no account", then: () => {
                  check(find(panel, "panelState")[0].text === "Add an account in Hyperbox", "setup, got " + find(panel, "panelState")[0].text)
                  check(find(panel, "panelCalendar").length === 0, "no calendar in setup")
                  panel.reset()
                  key(Qt.Key_N)
                  check(asked.length === 0, "no new message with no account")
                  panel.line = JSON.stringify(full)
              } },
            { what: "the mail and the day", until: () => find(panel, "panelThread").length === 2, then: () => {
                  check(find(panel, "panelState")[0].text === "7 unread", "the count")
                  check(find(panel, "panelThread")[1].detail === "No subject", "no subject")
                  check(find(panel, "panelMoreThreads")[0].detail === "5 more unread", "the rest")
                  const rows = find(panel, "panelEvent")
                  check(rows.length === 3, "three events, got " + rows.length)
                  check(rows[0].lead === "All day" && rows[0].soon === "", "a whole day has no countdown")
                  check(/^in 2[45] minutes$/.test(rows[1].soon), "the next event counts down, got " + rows[1].soon)
                  check(rows[2].soon === "" && rows[2].title === "No title", "a later event does not")
                  check(find(panel, "panelJoin").length === 1, "Join only where there is a link")
                  click(find(panel, "panelThread")[0])
                  took({ "do": "thread", id: 11, account: 2 }, "a thread")
                  click(find(panel, "panelMoreThreads")[0])
                  took({ "do": "inbox" }, "the rest")
                  click(rows[1])
                  took({ "do": "event", id: 21, date: "2026-12-29" }, "an event")
                  click(find(panel, "panelJoin")[0])
                  took({ "do": "join", id: 21 }, "Join")
                  click(find(panel, "panelCompose")[0])
                  took({ "do": "compose" }, "New Message")
                  check(find(panel, "panelOpen").length === 0, "Mail takes the place of Open")
                  click(find(panel, "panelMail")[0])
                  took({ "do": "mail" }, "Mail")
                  click(find(panel, "panelCalendar")[0])
                  took({ "do": "calendar" }, "Calendar")
              } },
            { what: "the keys", then: () => {
                  panel.reset()
                  key(Qt.Key_Return)
                  check(asked.length === 0 && dismissed === 0, "Enter with nothing chosen does nothing")
                  key(Qt.Key_Down); key(Qt.Key_Down); key(Qt.Key_Down); key(Qt.Key_Up)
                  key(Qt.Key_Return)
                  took({ "do": "thread", id: 11, account: 2 }, "Down, Down, Down, Up, Enter")
                  panel.reset()
                  key(Qt.Key_Up)
                  key(Qt.Key_Return)
                  took({ "do": "calendar" }, "Up from nothing is the last choice")
                  key(Qt.Key_N)
                  took({ "do": "compose" }, "N")
                  key(Qt.Key_M)
                  took({ "do": "mail" }, "M")
                  key(Qt.Key_C)
                  took({ "do": "calendar" }, "C")
                  key(Qt.Key_C, Qt.ControlModifier)
                  check(asked.length === 0, "Ctrl C is no choice")
                  key(Qt.Key_Escape)
                  check(asked.length === 0 && dismissed === 1, "Esc only closes")
                  dismissed = 0
                  panel.height = 260
              } },
            { what: "a low panel scrolls to the chosen row", then: () => {
                  const list = find(panel, "panelList")[0]
                  check(list.contentHeight > list.height, "it is too low for the list")
                  panel.reset()
                  for (let i = 0; i < 8; i++) key(Qt.Key_Down)
                  const row = find(panel, "panelEvent")[2]
                  check(row.activeFocus, "the last event is chosen")
                  const y = row.mapToItem(list, 0, 0).y
                  check(y >= 0 && y + row.height <= list.height, "and it shows, at " + y)
                  panel.height = Qt.binding(() => panel.implicitHeight)
                  panel.line = JSON.stringify({ ahead: 0, accounts: 1, unread: 0, fresh: false, threads: [], calendars: true,
                      today: [], more: 0, tomorrow: event(30, "Standup", 1200, {}) })
              } },
            { what: "a clear inbox and tomorrow", until: () => find(panel, "panelEvent").length === 1, then: () => {
                  check(find(panel, "panelState")[0].text === "No unread mail", "no mail")
                  check(find(panel, "panelEvent")[0].title === "Standup" && find(panel, "panelEvent")[0].dot === "", "tomorrow, with no dot for one account")
                  panel.line = JSON.stringify({ ahead: 0, accounts: 1, unread: 0, fresh: false, threads: [], calendars: false, today: [], more: 0, tomorrow: null })
              } },
            { what: "no mail and no calendars", then: () => {
                  check(find(panel, "panelList").length === 0, "no empty list")
              } }
        ]
    }
}
