import QtCore
import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Captures of the Agenda view on the real window (Main.qml) in the demo store. The out file name
// picks the state, the theme and the layout; the command line gives the window size and theme:
//   hb capture crates/app/tests/capture/AgendaView.qml <dir>/agenda-dark-classic-1280x800.png 1280 800 dark
// States: scrolled (December 2026), empty (no calendars on), one (one account), card (a row
// clicked at a narrow width), or the default opening on today.
Item {
    id: test
    readonly property bool busy: true
    readonly property var args: Qt.application.arguments.filter(a => !a.startsWith("-qmljsdebugger="))
    readonly property string out: args[2]
    readonly property string name: out.split("/").pop().toLowerCase()
    readonly property string state: name.includes("card") ? "card"
        : name.includes("scrolled") ? "scrolled" : name.includes("empty") ? "empty"
        : name.includes("one") ? "one" : ""
    readonly property string layout: name.includes("inverted") ? "inverted"
        : name.includes("islands") ? "islands" : "classic"
    readonly property string mode: name.includes("light") ? "light" : "dark"
    readonly property int windowWidth: Number(args[3])
    readonly property int windowHeight: Number(args[4])
    readonly property var main: mainLoader.item
    property int step: 0
    property double mark: 0
    property double sizeMark: Date.now()
    property bool cardClicked: false

    Settings { id: look; location: AppInfo.settingsFile; category: "appearance" }
    Settings {
        id: placement
        location: AppInfo.settingsFile
        category: "window"
        property rect normalBounds: Qt.rect(0, 0, 0, 0)
        property bool maximized: false
    }
    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: test.tick()
    }
    Component.onCompleted: {
        look.setValue("mode", test.mode)
        look.setValue("theme", "hyperbox")
        look.setValue("layout", test.layout)
        look.sync()
        // A capture starts at the asked size, not at a size a previous capture stored.
        placement.normalBounds = Qt.rect(0, 0, 0, 0)
        placement.maximized = false
        placement.sync()
        calendarSettings.setValue("wideViewMode", "agenda")
        calendarSettings.setValue("compactViewMode", "agenda")
        calendarSettings.setValue("openGroups", "[]")
        calendarSettings.sync()
        sizeMark = Date.now()
        mainLoader.active = true
    }
    Loader {
        id: mainLoader
        active: false
        sourceComponent: Main {
            width: test.windowWidth
            height: test.windowHeight
        }
    }
    function find(item, predicate) {
        if (!item) return null
        if (predicate(item)) return item
        for (const c of item.children) {
            const hit = find(c, predicate)
            if (hit) return hit
        }
        return null
    }
    function named(item, n) { return find(item, i => i.objectName === n) }
    function loading() {
        return !!test.agenda && (Object.keys(test.agenda.loadingChunks).length > 0 || test.agenda.nextActive)
    }
    property var calendar: null
    property var agenda: null
    Settings {
        id: calendarSettings
        location: AppInfo.settingsFile
        category: "calendar"
        property string wideViewMode: "week"
        property string compactViewMode: "day"
        property string openGroups: "[]"
    }
    function tick() {
        const main = test.main
        if (!main) return
        let resized = false
        if (main.width !== test.windowWidth) { main.width = test.windowWidth; resized = true }
        const extraHeight = main.contentItem.height > 0 ? main.contentItem.height - main.height : 0
        const wantedHeight = test.windowHeight - Math.max(0, extraHeight)
        if (main.height !== wantedHeight) { main.height = wantedHeight; resized = true }
        if (resized) test.sizeMark = Date.now()
        if (Date.now() - test.sizeMark < 300) return
        switch (step) {
        case 0: {
            const shell = find(main.contentItem, i => i.item?.listPane !== undefined)?.item
            if (!main.mailReady || !shell?.mailboxChosen) return
            // Start on all accounts, not the mailbox a previous capture last showed.
            if (test.state !== "one") shell.chooseAccount(-1)
            main.showWorkspace(true)
            step = 1
            return
        }
        case 1:
            test.calendar = named(main.contentItem, "calendarLoader")?.item
            if (!main.displayingCalendar || !test.calendar?.week?.startDate || !test.calendar.defaultCalendar) return
            test.agenda = named(test.calendar, "calendarAgenda")
            Theme.motionScale = 0
            if (test.state === "one") {
                const account = test.calendar.accounts.find(a => a.name === "Work")
                    ?? test.calendar.accounts[test.calendar.accounts.length - 1]
                test.calendar.chooseScope(account.key)
            } else if (test.state === "empty") {
                const keys = []
                for (const a of test.calendar.accounts) for (const c of a.calendars) keys.push(c.key)
                test.calendar.hiddenCalendars = keys
                test.calendar.request("calendars")
            }
            step = 2
            return
        case 2:
            if (test.calendar.viewMode !== "agenda") test.calendar.changeView("agenda")
            step = 3
            return
        case 3:
            if (!test.agenda?.opened || !test.agenda.rows.length || loading()) return
            if (test.state === "empty" && test.agenda.events.length > 0) return
            if (test.state === "one" && test.agenda.events.length === 0) return
            if (test.state === "scrolled") {
                if (test.agenda.topDate.getFullYear() !== 2026 || test.agenda.topDate.getMonth() !== 11
                        || test.agenda.topDate.getDate() !== 23) {
                    test.agenda.scrollToDay(new Date(2026, 11, 23, 12))
                    return
                }
                if (loading()) return
            }
            if (test.state === "card" && !test.calendar.eventCard?.opened) {
                if (!test.cardClicked) {
                    const key = test.agenda.selectedOccurrence?.key ?? ""
                    const slot = find(test.agenda, i => i.objectName === "calendarAgendaSlot"
                        && i.kind === "event" && i.visible && i.occurrence?.key === key)
                    if (slot) {
                        test.agenda.chooseRow(slot.day, slot.occurrence, slot.anchorItem, null)
                        test.cardClicked = true
                    }
                }
                return
            }
            mark = Date.now()
            step = 4
            return
        case 4:
            if (Date.now() - mark < 700) return
            main.contentItem.grabToImage(image => {
                image.saveToFile(test.out)
                Qt.exit(0)
            })
            step = 5
            return
        }
    }
}
