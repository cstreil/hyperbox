import QtQuick
import Hyperbox
import Hyperbox.Ui

// Capture driver for EventDetailsPane, at 588x740. The out file name picks the state:
//   hyperbox-capture file://$PWD/crates/app/tests/capture/EventDetailsPaneCapture.qml <out>/guests-light.png 588 740 light
Rectangle {
    id: root
    property bool busy: true
    readonly property var args: Qt.application.arguments.filter(a => !a.startsWith("-qmljsdebugger="))
    readonly property string out: args[2] ?? ""
    readonly property string state: out.includes("conflict") ? "conflict" : out.includes("own") ? "own" : out.includes("empty") ? "empty" : "guests"
    color: Theme.pageGround

    function guestsEvent() {
        return {
            key: "e:1", title: "Offsite venue visit", calendar: "Team", account: "Fastmail", accountId: 1,
            tone: 4, shade: 1, startMs: new Date(2026, 10, 13, 10, 0).getTime(), endMs: new Date(2026, 10, 13, 12, 0).getTime(),
            startDate: "2026-11-13", endDate: "2026-11-13", allDay: false,
            location: "The print works, Hall 2",
            notes: "Please bring the floor plan. We look at Hall 2 first, then the terrace, and decide on the spot if we book it for January.",
            guests: [
                { name: "Sara Nabil", email: "sara@example.com", status: "organizer" },
                { name: "Omar Farouk", email: "omar@example.com", status: "accepted" },
                { name: "Karim Mansour", email: "karim@example.com", status: "tentative" },
                { name: "You", email: "me@example.com", status: "unanswered" }
            ],
            role: "guest", response: "unanswered", canRespond: true, canRemove: true, editable: false,
            cancelled: false, pending: false
        }
    }
    function ownEvent() {
        return {
            key: "e:2", title: "Product sync", calendar: "Team", account: "Fastmail", accountId: 1,
            tone: 4, shade: 1, startMs: new Date(2026, 10, 13, 13, 30).getTime(), endMs: new Date(2026, 10, 13, 14, 30).getTime(),
            startDate: "2026-11-13", endDate: "2026-11-13", allDay: false,
            location: "Room 4", notes: "Review the launch checklist and the hall layout.",
            guests: [], role: "organizer", response: "", canRespond: false, canRemove: true, editable: true,
            cancelled: false, pending: false
        }
    }
    function conflictEvent() {
        return {
            key: "e:3", title: "Product sync", calendar: "Team", account: "Fastmail", accountId: 1,
            tone: 4, shade: 1, startMs: new Date(2026, 10, 13, 13, 30).getTime(), endMs: new Date(2026, 10, 13, 14, 30).getTime(),
            startDate: "2026-11-13", endDate: "2026-11-13", allDay: false,
            location: "Room 4", notes: "Review the launch checklist and the hall layout.",
            guests: [], role: "organizer", response: "", canRespond: false, canRemove: true, editable: true,
            cancelled: false, pending: false,
            conflict: {
                calendar: "c:1", uid: "uid-3", kind: "edit", provider: "Google", title: "Product sync",
                head: "Google has a newer version",
                body: "It also changed in Google after your change. You see your version until you choose.",
                rows: [
                    { label: "Time", mine: "1:30 PM – 2:30 PM", theirs: "2:00 PM – 3:00 PM", mineNote: "", theirsNote: "", long: false },
                    { label: "Place", mine: "Garden room", theirs: "Room 4", mineNote: "", theirsNote: "", long: false },
                    { label: "Guests", mine: "3 guests", theirs: "4 guests", mineNote: "", theirsNote: "", long: false }
                ],
                guests: 0
            }
        }
    }
    function chosenEvent() {
        return root.state === "guests" ? root.guestsEvent() : root.state === "own" ? root.ownEvent()
            : root.state === "conflict" ? root.conflictEvent() : null
    }

    Loader {
        id: paneLoader
        anchors.fill: parent
        source: "../../qml/EventDetailsPane.qml"
        onLoaded: root.apply()
    }
    function apply() {
        if (!paneLoader.item) return
        paneLoader.item.markColor = Theme.accountColor(4)
        paneLoader.item.event = root.chosenEvent()
    }
    Component.onCompleted: {
        Format.locale = Qt.locale("en_US")
        root.apply()
    }
    Timer { interval: 600; running: true; onTriggered: root.busy = false }
}
