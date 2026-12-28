import QtCore
import QtQuick
import QtQuick.Templates as T
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// The Agenda view through the real window and demo store: opening from Week, the demo week's
// rows and order, multi-day events, gap lines, the now line, chunk loading without a jump, Today,
// the mini month, J/K and the arrows, edit and delete, answering an invitation, New event, hidden
// calendars, scope, reload position, the narrow card and the saved view.
Item {
    id: test
    readonly property bool busy: driver.busy
    readonly property int timeout: 45000
    readonly property var main: mainLoader.item
    readonly property var overlay: probe.overlay
    property var calendar: null
    property var agenda: null
    property var list: null
    property bool started: false
    property var anchorItem: null
    property real anchorY: 0
    property real beforeEnd: 0
    property real beforeStart: 0
    property int beforeRevision: 0
    property string keepKey: ""
    property string keepScope: ""
    property double keepY: 0
    property int keepDay: 0
    property double wheelClock: 1000
    property double mark: 0
    property bool narrowed: false
    property bool widened: false
    property double clickMark: 0
    property real scrollBy: 0
    property var watchRow: null
    property string watchKey: ""
    property real watchY: 0
    property string watchIssue: ""
    property int watchFrames: 0
    property bool watching: false
    property var bigPage: null
    property var bigAgenda: null
    property var bigList: null
    property int bigRevision: 0
    property int bigPool: 0
    property int reloadTick: 0

    Settings { id: calendarSettings; location: AppInfo.settingsFile; category: "calendar" }
    Loader {
        id: mainLoader
        active: false
        sourceComponent: Main { width: 1280; height: 800 }
    }
    Item {
        id: probe
        parent: test.main ? test.main.contentItem : null
        readonly property var overlay: T.Overlay.overlay
    }
    TestEvent { id: input }
    QtObject {
        id: bigModel
        property string initialDate: "2026-11-12"
        property string weekJson: "{}"
        property string error: ""
        property bool loading: false
        property bool onlineMode: false
        property var ranges: ({})
        property int serial: 0
        signal calendarStatus(string key, string state, string message)
        signal openConsent(string url)
        signal refreshFinished(string key, string start, string state, string message, real retryAfterSeconds)
        signal eventCreated(string requestId, string error, bool uncertain)
        signal writeConsentChanged(string requestId, bool waiting)
        signal rangeReady(string start, string mode)
        function newEventId() { return "big-" + ++serial }
        function accountsJson() {
            return [{ key: "a:1", name: "Work", address: "work@example.com", tone: 1,
                provider: "Google", connected: true,
                calendars: [{ key: "c:1", name: "Team", shade: 1, writable: true, primary: true }] }]
        }
        function keyOfDay(dayNum) {
            const d = new Date(1970, 0, 1, 12)
            d.setDate(d.getDate() + dayNum)
            return Qt.formatDate(d, "yyyy-MM-dd")
        }
        function loadWeek(start, scope, hidden) {
            weekJson = JSON.stringify({ startDate: start, accounts: accountsJson(), picks: [], events: [] })
        }
        function loadMonth(start, scope, hidden) { loadWeek(start, scope, hidden) }
        function agendaWindow() { return "2026-10-01 2027-02-01" }
        function prefetch(start, mode, scope, hidden) {
            const prefix = "agenda:"
            if (!String(mode).startsWith(prefix)) return
            const days = Number(String(mode).slice(prefix.length))
            const p = String(start).split("-").map(Number)
            const startDay = Date.UTC(p[0], p[1] - 1, p[2]) / 86400000
            const baseDay = Date.UTC(2026, 9, 29) / 86400000
            const events = []
            for (let i = 0; i < 500; ++i) {
                const offset = Math.floor(i / 9)
                const j = i % 9
                const day = baseDay + offset
                if (day < startDay || day >= startDay + days) continue
                const allDay = j === 0
                const startMinute = allDay ? 0 : 480 + (j - 1) * 60
                const startMs = day * 86400000 + startMinute * 60000
                events.push({
                    key: "g:" + (i + 1), title: "Generated event " + (i + 1),
                    allDay: allDay, day: day - startDay, span: 1,
                    startMinute: startMinute, endMinute: allDay ? 1440 : startMinute + 60,
                    startDate: keyOfDay(day), endDate: allDay ? keyOfDay(day + 1) : keyOfDay(day),
                    startMs: startMs, endMs: allDay ? (day + 1) * 86400000 : startMs + 60 * 60000,
                    location: j === 1 ? "Room " + (1 + offset % 5) : "", notes: "",
                    role: "organizer", response: "", editable: true, canRespond: false, canRemove: false,
                    cancelled: false, pending: false, recurringInstance: false,
                    tone: 1, shade: 1, calendarKey: "c:1", calendar: "Team", account: "Work",
                    accountId: 1, guests: [], etag: "v" + i, joinUrl: "", webUrl: ""
                })
            }
            ranges[start + "|" + mode] = JSON.stringify({
                startDate: start, accounts: accountsJson(), picks: [], events: events
            })
            Qt.callLater(() => bigModel.rangeReady(start, mode))
        }
        function cachedRange(start, mode, scope, hidden) { return ranges[start + "|" + mode] ?? "" }
    }
    Loader {
        id: bigLoader
        anchors.fill: parent
        active: false
        visible: active
        sourceComponent: CalendarWeekPage {
            anchors.fill: parent
            demoMode: true
            weekModel: bigModel
        }
    }
    Component.onCompleted: mainLoader.active = true
    onBusyChanged: if (!busy && mainLoader.active) mainLoader.active = false

    function find(item, predicate) {
        if (!item) return null
        if (predicate(item)) return item
        for (const child of item.children) {
            const found = find(child, predicate)
            if (found) return found
        }
        return null
    }
    function named(item, name) {
        return find(item, i => i.objectName === name)
    }
    function shown(item) {
        if (!item) return false
        for (let p = item; p; p = p.parent) {
            if (p.visible === false || p.opacity === 0 || p.enabled === false) return false
            if (p === test.main?.contentItem || p === test.overlay) break
        }
        return true
    }
    function click(item, x = item?.width / 2, y = item?.height / 2) {
        if (!item || !shown(item) || item.width <= 0 || item.height <= 0) return false
        input.mouseClick(item, x, y, Qt.LeftButton, Qt.NoModifier, -1)
        return true
    }
    function key(code, modifiers = Qt.NoModifier) {
        if (test.main) test.main.requestActivate()
        input.keyClick(code, modifiers, -1)
    }
    function type(text) {
        if (test.main) test.main.requestActivate()
        for (const c of text) input.keyClickChar(c, Qt.NoModifier, -1)
    }
    function check(ok, message) { if (!ok) throw Error(message) }
    function dayOf(month, day) { return test.agenda.dayNumber(new Date(2026, month, day, 12)) }
    function dayNumOf(item) { return item ? item.dayDate : null }
    function rowButton(title, month, day) {
        return find(test.agenda, i => i.objectName === "agendaEventRow" && i.visible
            && i.occurrence?.title === title && i.dayDate?.getMonth() === month && i.dayDate?.getDate() === day)
    }
    function rowVisible(title, month, day) {
        const button = rowButton(title, month, day)
        if (!button) return null
        const at = button.mapToItem(test.list, 0, 0)
        return at.y >= -button.height / 2 && at.y < test.list.height ? button : null
    }
    function screenY(item) { return item ? item.mapToItem(test, 0, 0).y : NaN }
    function eventTitles(dayNumber) {
        return test.agenda.eventRows.filter(r => dayNumber === undefined || r.day === dayNumber).map(r => r.occurrence.title)
    }
    function miniDay(day, month) {
        return find(test.calendar, i => i.dateValue !== undefined && i.dateValue.getDate() === day
            && i.dateValue.getMonth() === month && i.clicked !== undefined && test.shown(i))
    }
    function viewButton(text) {
        const modes = named(test.calendar, "calendarViewMode")
        return find(modes, i => i.visible && i.text === text && i.Accessible.role === Accessible.RadioButton)
    }
    function toolbarButton(text) {
        return find(test.calendar, i => i.clicked !== undefined && i.text === text && test.shown(i)
            && i.height > 20 && i.height < 42 && i.objectName !== "agendaEventRow")
    }
    function sidebar() { return named(test.calendar, "calendarWeekSidebar") }
    function menuItem(text) {
        return find(test.overlay, i => test.shown(i) && i.triggered !== undefined && i.text === text)
    }
    function popup(name) { return find(test.calendar, i => i.item?.objectName === name)?.item }
    function actionPanel() { return popup("calendarEventAction") }
    function editor() { return popup("calendarEventEditor") }
    function quick() { return popup("calendarQuickCreate") }
    function pane() { return find(test.calendar, i => i.objectName === "eventDetailsPane") }
    function nowDelegate() {
        return find(test.list, i => i.kind === "now" && i.visible)
    }
    function notch(angle) {
        const before = test.list.contentY
        input.mouseWheel(test.list, test.list.width / 2, test.list.height / 2,
            Qt.NoButton, Qt.NoModifier, 0, angle, -1)
        test.scrollBy += test.list.contentY - before
    }
    function scrollBar() { return find(test.agenda, i => i.objectName === "agendaScrollBar") }
    function pressScrollBar(y) {
        const bar = test.scrollBar()
        if (!bar || !test.shown(bar)) { check(false, "the scroll bar is shown"); return false }
        const before = test.list.contentY
        test.click(bar, bar.width / 2, Math.max(0, Math.min(bar.height - 1, y)))
        test.scrollBy += test.list.contentY - before
        return true
    }
    function loading() {
        return test.agenda ? Object.keys(test.agenda.loadingChunks).length > 0 || test.agenda.nextActive : false
    }
    function rowNear(y) {
        return find(test.list, i => i.objectName === "agendaEventRow" && i.visible && !!i.occurrence
            && i.mapToItem(test.list, 0, 0).y <= y
            && i.mapToItem(test.list, 0, 0).y + i.height > y)
    }
    function watchRowNow() {
        return find(test.list, i => i.objectName === "agendaEventRow" && i.visible && !!i.occurrence
            && (i.occurrence.key + ":" + i.dayDate.getTime()) === test.watchKey)
    }
    function rebaseWatch() {
        const row = test.rowNear(test.list.height / 2) ?? test.rowNear(0)
        if (!row) { test.watchRow = null; return }
        test.watchRow = row
        test.watchKey = row.occurrence.key + ":" + row.dayDate.getTime()
        test.watchY = test.screenY(row)
        test.scrollBy = 0
    }
    function startWatch() {
        test.watchIssue = ""
        test.watchFrames = 0
        test.watchRow = null
        test.scrollBy = 0
        test.rebaseWatch()
        test.watching = true
    }
    function stopWatch() {
        test.watching = false
        check(test.watchFrames > 0, "the frame watch saw frames")
        check(test.watchIssue === "", "anchor jump: " + test.watchIssue)
    }
    function checkWatch() {
        if (!test.watching) return
        test.watchFrames++
        const row = test.watchRow !== null ? test.watchRowNow() : null
        if (row) {
            test.watchRow = row
            const expected = test.watchY - test.scrollBy
            const y = test.screenY(row)
            if (Math.abs(y - expected) > 1.5 && !test.watchIssue)
                test.watchIssue = test.watchKey + " at " + y.toFixed(1) + ", expected " + expected.toFixed(1)
            return
        }
        test.rebaseWatch()
    }
    FrameAnimation {
        running: test.watching
        onTriggered: test.checkWatch()
    }
    function openMonthAndState() {
        test.calendar = test.named(test.main.contentItem, "calendarLoader")?.item
        test.agenda = test.calendar ? test.named(test.calendar, "calendarAgenda") : null
        test.list = test.agenda ? test.named(test.agenda, "calendarAgendaList") : null
    }

    StepDriver {
        id: driver
        windows: test.main ? [test.main] : []
        interval: 40
        timeout: 15000
        steps: [
            { what: "the demo window opens on Calendar",
              until: () => {
                  if (!test.main) return false
                  test.main.width = 1280
                  test.main.height = 800
                  if (!test.main.mailReady) return false
                  if (!test.started) {
                      test.main.showWorkspace(true)
                      test.started = true
                      return false
                  }
                  test.openMonthAndState()
                  return test.main.displayingCalendar && !!test.calendar?.week?.startDate
                      && !!test.calendar.defaultCalendar && test.calendar.activePage
              },
              then: () => { Theme.motionScale = 0 } },
            { what: "Agenda opens from the view switch",
              until: () => {
                  if (test.calendar.viewMode !== "agenda") {
                      const button = test.viewButton("Agenda")
                      return button ? (test.click(button), false) : false
                  }
                  return test.agenda?.opened && test.agenda.rows.length > 0
                      && test.agenda.topDate.getDate() === 12 && test.agenda.topDate.getMonth() === 10
              },
              then: () => {
                  check(test.calendar.agendaWide, "a 1280 page shows the details pane")
                  check(Math.round(test.agenda.width) === 452, "the list is 452 px wide, got " + test.agenda.width)
                  check(test.pane()?.visible && test.pane().event?.key === test.calendar.selectedKey,
                      "the details pane shows the selected event")
              } },
            { what: "today's rows, order and the now line", then: () => {
                  const today = test.dayOf(10, 12)
                  check(JSON.stringify(test.eventTitles(today)) === JSON.stringify([
                      "Dalia’s birthday", "Ferrous Days", "Standup", "Q4 offsite planning",
                      "Omar Ali · 30 min meeting", "Product sync", "Call with the landlord", "Deploy window"]),
                      "today's order: " + JSON.stringify(test.eventTitles(today)))
                  const rows = test.agenda.rows
                  const fi = rows.findIndex(r => r.kind === "event" && r.occurrence.title === "Product sync")
                  const ni = rows.findIndex(r => r.kind === "now" && r.day === today)
                  const ci = rows.findIndex(r => r.kind === "event" && r.occurrence.title === "Call with the landlord")
                  check(fi >= 0 && ni === fi + 1 && ci === ni + 1, "the now line sits between 2:20 PM's events")
                  const nowItem = test.nowDelegate()
                  check(!!find(nowItem, i => i.text === "2:20 PM" && i.visible), "the now line shows the clock")
                  // A multi-day event shows on each of its days, with its day number.
                  check(test.rowButton("Ferrous Days", 10, 11)?.detailText === "Day 1 of 3", "Ferrous Days day 1")
                  check(test.rowButton("Ferrous Days", 10, 12)?.detailText === "Day 2 of 3", "Ferrous Days day 2")
                  check(test.rowButton("Ferrous Days", 10, 13)?.detailText === "Day 3 of 3", "Ferrous Days day 3")
                  check(test.rowButton("Trip to Alexandria", 10, 13)?.detailText === "Day 1 of 4", "Trip day 1")
                  // The running or next timed event of today is selected; nothing is changed by selecting.
                  check(test.agenda.selectedOccurrence?.title === "Product sync",
                      "selected on opening: " + test.agenda.selectedOccurrence?.title)
                  check(test.calendar.selectedKey === test.agenda.selectedOccurrence?.key, "the page holds the selection")
                  check(test.pane().event?.title === "Product sync", "pane event")
                  // Gap line copy: two days, a range and another month.
                  check(test.agenda.gapText(test.dayOf(10, 16), test.dayOf(10, 18)) === "Nothing on Monday 16 and Tuesday 17",
                      "two-day gap: " + test.agenda.gapText(test.dayOf(10, 16), test.dayOf(10, 18)))
                  check(test.agenda.gapText(test.dayOf(10, 17), test.dayOf(10, 23)) === "Nothing on Tuesday 17 to Sunday 22",
                      "range gap: " + test.agenda.gapText(test.dayOf(10, 17), test.dayOf(10, 23)))
                  check(test.agenda.gapText(test.dayOf(11, 16), test.dayOf(11, 18)) === "Nothing on Wed 16 Dec and Thu 17 Dec",
                      "December gap: " + test.agenda.gapText(test.dayOf(11, 16), test.dayOf(11, 18)))
                  check(test.agenda.gapText(test.dayOf(10, 30), test.dayOf(11, 3)) === "Nothing on Mon 30 Nov to Wed 2 Dec",
                      "month-crossing gap: " + test.agenda.gapText(test.dayOf(10, 30), test.dayOf(11, 3)))
              } },
            { what: "the list has the focus and names its rows",
              until: () => test.list.activeFocus,
              then: () => {
                  check(test.list.Accessible.role === Accessible.List, "the list has the list role")
                  const row = test.rowButton("Dalia’s birthday", 10, 12)
                  check(!!row && row.Accessible.role === Accessible.ListItem, "an event row is a list item")
                  check(row.Accessible.name.includes("Dalia’s birthday") && row.Accessible.name.includes("All day"),
                      "the row name has its time and title: " + row.Accessible.name)
              } },
            { what: "the opening chunks settle",
              until: () => !test.loading() },
            { what: "the wheel loads the later chunk without a jump", until: () => {
                  if (!test.watching) {
                      test.beforeEnd = test.agenda.loadedEnd
                      test.startWatch()
                  }
                  if (test.agenda.loadedEnd > test.beforeEnd) return true
                  test.notch(-120)
                  return false
              },
              then: () => {
                  test.stopWatch()
                  check(test.agenda.events.some(e => e.title === "New year review"), "a later event loaded")
                  check(test.rowButton("Winter break", 11, 24)?.detailText === "Day 2 of 5", "Winter break day 2")
                  check(test.agenda.selectedOccurrence?.title === "Product sync", "selection kept on load later")
              } },
            { what: "the wheel loads the earlier chunk without a jump", until: () => {
                  if (!test.watching) {
                      if (test.agenda.topDate.getDate() !== 12 || test.agenda.topDate.getMonth() !== 10) {
                          test.click(test.toolbarButton("Today"))
                          return false
                      }
                      test.beforeStart = test.agenda.loadedStart
                      test.startWatch()
                  }
                  if (test.agenda.loadedStart < test.beforeStart) return true
                  test.notch(120)
                  return false
              },
              then: () => {
                  test.stopWatch()
                  check(test.agenda.loadedStart === test.dayOf(8, 3),
                      "the earlier chunk starts 3 September, got " + test.agenda.keyOfDay(test.agenda.loadedStart))
                  check(test.agenda.events.some(e => e.title === "October planning"), "October planning loaded")
                  check(test.agenda.selectedOccurrence?.title === "Product sync", "selection kept on load earlier")
                  check(test.agenda.rows.some(r => r.kind === "gap" && test.agenda.gapText(r.day, r.endDay).includes("Oct")),
                      "a gap line names October")
              } },
            { what: "the scroll bar loads later chunks without a jump", until: () => {
                  if (!test.watching) {
                      test.beforeEnd = test.agenda.loadedEnd
                      test.startWatch()
                      test.pressScrollBar(test.scrollBar().height - 8)
                  }
                  return test.agenda.loadedEnd > test.beforeEnd && !test.loading()
              },
              then: () => {
                  test.stopWatch()
                  check(test.agenda.events.some(e => e.title === "New year review"), "later events loaded from the scroll bar")
              } },
            { what: "the scroll bar loads earlier chunks without a jump", until: () => {
                  if (!test.watching) {
                      test.beforeStart = test.agenda.loadedStart
                      test.startWatch()
                      test.pressScrollBar(8)
                  }
                  return test.agenda.loadedStart < test.beforeStart && !test.loading()
              },
              then: () => {
                  test.stopWatch()
                  check(test.agenda.events.some(e => e.title === "October planning"), "October planning loaded")
                  check(test.agenda.rows.some(r => r.kind === "gap" && test.agenda.gapText(r.day, r.endDay).includes("Oct")),
                      "a gap line names October")
              } },
            { what: "Today returns to the 12th", until: () => {
                  test.click(test.toolbarButton("Today"))
                  return test.agenda.topDate.getDate() === 12 && test.agenda.topDate.getMonth() === 10
                      && !test.loading()
              } },
            { what: "the mini month marks the day in view; a gap day scrolls to its line",
              until: () => test.miniDay(12, 10)?.within === true,
              then: () => { check(test.miniDay(10, 10)?.within === false, "only today is marked")
                  check(test.click(test.miniDay(5, 10)), "click 5 November") } },
            { what: "a gap day shows its line", until: () => test.agenda.topDate.getDate() === 5
                  && test.miniDay(5, 10)?.within === true,
              then: () => {
                  const gap = find(test.list, i => i.kind === "gap" && i.visible
                      && i.mapToItem(test.list, 0, 0).y > -1 && i.mapToItem(test.list, 0, 0).y < test.list.height)
                  check(!!gap, "a gap line is built")
                  check(!!find(gap, i => String(i.text).startsWith("Nothing on") && String(i.text).includes("Oct") && i.visible),
                      "gap text " + find(gap, i => String(i.text).startsWith("Nothing on"))?.text)
              } },
            { what: "the mini month moves months and the title follows",
              until: () => {
                  if (test.agenda.topDate.getMonth() !== 11) {
                      const next = find(test.sidebar(), i => i.clicked !== undefined && i.text === "Next month" && test.shown(i))
                      if (next) test.click(next)
                      return false
                  }
                  return test.miniDay(1, 11)?.within === true
                      && named(test.calendar, "calendarTitle")?.text === "December"
              },
              then: () => {
                  check(test.miniDay(1, 11)?.within === true, "the mini month marks the day in view in December")
              } },
            { what: "a day with events in December",
              until: () => {
                  test.click(test.miniDay(23, 11))
                  return test.agenda.topDate.getDate() === 23 && test.agenda.topDate.getMonth() === 11
                      && test.miniDay(23, 11)?.within === true
              },
              then: () => {
                  check(test.miniDay(23, 11)?.within === true, "23 December marked")
                  check(test.rowButton("Winter break", 11, 23)?.detailText === "Day 1 of 5", "Winter break day 1")
              } },
            { what: "Today scrolls back to now",
              until: () => { test.click(test.toolbarButton("Today")); return test.agenda.topDate.getDate() === 12
                  && test.agenda.topDate.getMonth() === 10
                  && test.miniDay(12, 10)?.within === true },
              then: () => {
                  const now = test.nowDelegate()
                  check(!!now && test.shown(now), "the now line is on screen")
                  const at = now.mapToItem(test.list, 0, 0)
                  check(at.y >= 0 && at.y < test.list.height, "now line at " + at.y)
                  check(test.miniDay(12, 10)?.within === true, "12 November marked again")
              } },
            // Search filters the rows and clearing it puts them back.
            { what: "the search takes the keys",
              until: () => {
                  const field = named(test.calendar, "calendarSearch")
                  if (!test.main.active) { test.main.requestActivate(); return false }
                  if (field?.input?.activeFocus) return true
                  key(Qt.Key_Slash)
                  return field?.input?.activeFocus === true
              },
              then: () => type("Dentist") },
            { what: "search filters the agenda", until: () => test.calendar.searchText === "dentist",
              then: () => {
                  check(test.agenda.eventRows.length === 1 && test.agenda.eventRows[0].occurrence.title === "Dentist",
                      "search rows: " + JSON.stringify(test.eventTitles()))
              } },
            { what: "Esc clears the search", until: () => {
                  key(Qt.Key_Escape)
                  return test.calendar.searchText === "" && test.agenda.eventRows.length > 5
              } },
            // Selection: J/K, Up/Down, Home/End.
            { what: "a click selects Q4 offsite planning",
              until: () => {
                  if (test.agenda.selectedOccurrence?.title === "Q4 offsite planning") return true
                  const row = test.rowVisible("Q4 offsite planning", 10, 12)
                  if (!row) {
                      test.click(test.toolbarButton("Today"))
                      return false
                  }
                  test.click(row)
                  return false
              } },
            { what: "J and K move through events", then: () => {
                  test.key(Qt.Key_J)
                  check(test.agenda.selectedOccurrence?.title === "Omar Ali · 30 min meeting",
                      "J selects the next event: " + test.agenda.selectedOccurrence?.title)
                  test.key(Qt.Key_K)
                  check(test.agenda.selectedOccurrence?.title === "Q4 offsite planning",
                      "K selects the previous event: " + test.agenda.selectedOccurrence?.title)
                  test.key(Qt.Key_Down)
                  check(test.agenda.selectedOccurrence?.title === "Omar Ali · 30 min meeting", "Down moves to the next")
                  test.key(Qt.Key_Up)
                  check(test.agenda.selectedOccurrence?.title === "Q4 offsite planning", "Up moves to the previous")
              } },
            { what: "Home and End go to the first and last events", then: () => {
                  test.key(Qt.Key_Home)
                  check(test.agenda.selectedOccurrence?.title === "October planning",
                      "Home selects the first loaded event: " + test.agenda.selectedOccurrence?.title)
                  test.key(Qt.Key_End)
                  check(test.agenda.selectedOccurrence?.title === "Lunch with the team",
                      "End selects the last loaded event: " + test.agenda.selectedOccurrence?.title)
                  test.click(test.toolbarButton("Today"))
              } },
            // The now line follows the clock.
            { what: "the now line moves with the clock",
              until: () => {
                  if (test.agenda.topDate.getDate() !== 12 || test.agenda.topDate.getMonth() !== 10) return false
                  if (test.calendar.demoMode) {
                      test.calendar.demoMode = false
                      Format.clockMs = new Date(2026, 10, 12, 10, 30).getTime()
                      return false
                  }
                  const today = test.dayOf(10, 12)
                  const rows = test.agenda.rows
                  const oi = rows.findIndex(r => r.kind === "event" && r.occurrence.title === "Omar Ali · 30 min meeting")
                  const ni = rows.findIndex(r => r.kind === "now" && r.day === today)
                  return ni === oi + 1
              },
              then: () => {
                  const now = test.nowDelegate()
                  check(!!find(now, i => i.text === "10:30" && i.visible), "the now line shows 10:30")
                  test.calendar.demoMode = true
                  test.mark = Date.now()
              } },
            { what: "the now line returns to 14:20", until: () => {
                  if (Date.now() - test.mark < 200) return false
                  const today = test.dayOf(10, 12)
                  const rows = test.agenda.rows
                  const pi = rows.findIndex(r => r.kind === "event" && r.occurrence.title === "Product sync")
                  return rows[pi + 1]?.kind === "now" && rows[pi + 1]?.day === today
              } },
            // Edit with E, then delete with Delete.
            { what: "E edits the selected event",
              until: () => {
                  if (!test.rowVisible("Q4 offsite planning", 10, 12)) return false
                  test.click(test.rowVisible("Q4 offsite planning", 10, 12))
                  return test.agenda.selectedOccurrence?.title === "Q4 offsite planning"
              },
              then: () => { test.key(Qt.Key_E) } },
            { what: "the editor opens and saves a new title",
              until: () => test.editor()?.opened,
              then: () => {
                  const title = named(test.editor()?.contentItem, "editEventTitle")
                  check(!!title, "the title field")
                  title.forceActiveFocus()
                  title.selectAll()
                  test.type("Q4 offsite planning edited")
                  test.click(named(test.editor()?.contentItem, "saveEditedEvent"))
              } },
            { what: "the edited event shows selected",
              until: () => !test.editor()?.visible && test.agenda.selectedOccurrence?.title === "Q4 offsite planning edited",
              then: () => check(!!test.rowButton("Q4 offsite planning edited", 10, 12), "the edited row") },
            // Answer the open invitation from Interview debrief.
            { what: "scroll to 13 November and open the invitation",
              until: () => {
                  if (test.agenda.topDate.getDate() !== 13) {
                      test.click(test.miniDay(13, 10))
                      return false
                  }
                  const row = test.rowVisible("Interview debrief", 10, 13)
                  if (!row) return false
                  test.click(row)
                  return test.agenda.selectedOccurrence?.title === "Interview debrief"
              },
              then: () => {
                  const row = test.rowButton("Interview debrief", 10, 13)
                  check(row.openInvitation === true, "an open invitation has a hollow bar")
                  check(row.detailText === "Sara Nabil invites you", "inviter text: " + row.detailText)
                  check(!!find(row, i => i.text === "Reply" && i.visible), "Reply shows")
                  check(test.pane().event?.response === "unanswered", "selecting did not answer")
              } },
            { what: "the answer bar lays out its choices", until: () => {
                  const yes = named(test.pane(), "eventAnsweryes")
                  const no = named(test.pane(), "eventAnswerno")
                  return !!yes && yes.visible && yes.width > 0 && !!no && no.width > 0
                      && no.mapToItem(test.pane(), 0, 0).x > yes.mapToItem(test.pane(), 0, 0).x + yes.width
              },
              then: () => { check(test.click(named(test.pane(), "eventAnsweryes")), "click the Yes answer") } },
            { what: "the invitation is answered",
              until: () => test.agenda.events.find(e => e.title === "Interview debrief")?.response === "yes"
                  && !test.rowButton("Interview debrief", 10, 13)?.openInvitation,
              then: () => {
                  check(test.agenda.selectedOccurrence?.title === "Interview debrief", "the selected event stays")
                  check(!find(test.rowButton("Interview debrief", 10, 13), i => i.text === "Reply" && i.visible), "Reply is gone")
              } },
            // Delete the selected Deploy window; the next event becomes selected.
            { what: "Delete opens the action panel",
              until: () => {
                  test.click(test.toolbarButton("Today"))
                  if (test.agenda.topDate.getDate() !== 12) return false
                  const row = test.rowVisible("Deploy window", 10, 12)
                  if (!row) return false
                  test.click(row)
                  return test.agenda.selectedOccurrence?.title === "Deploy window"
              },
              then: () => { test.key(Qt.Key_Delete) } },
            { what: "the delete is confirmed",
              until: () => test.actionPanel()?.opened,
              then: () => { test.click(named(test.actionPanel()?.contentItem, "calendarActionConfirm")) } },
            { what: "the event leaves and the next one is selected",
              until: () => !test.agenda.events.some(e => e.title === "Deploy window")
                  && test.agenda.selectedOccurrence?.title === "Ferrous Days",
              then: () => {
                  check(!test.rowButton("Deploy window", 10, 12), "the deleted row is gone")
                  check(test.agenda.selectedEntry()?.day === test.dayOf(10, 13), "the next day's event is selected")
              } },
            // New event with N appears selected.
            { what: "N opens a new event on the day in view",
              until: () => {
                  if (test.agenda.topDate.getDate() !== 12) {
                      test.click(test.toolbarButton("Today"))
                      return false
                  }
                  return true
              },
              then: () => {
                  test.list.forceActiveFocus(Qt.TabFocusReason)
                  test.key(Qt.Key_N)
              } },
            { what: "the new event title is typed",
              until: () => test.quick()?.opened,
              then: () => { test.type("Agenda new event") } },
            { what: "the new event is saved",
              until: () => named(test.quick()?.contentItem, "calendarDraftSave")?.enabled === true,
              then: () => { test.click(named(test.quick()?.contentItem, "calendarDraftSave")) } },
            { what: "the new event shows selected",
              until: () => !test.quick()?.visible && test.agenda.selectedOccurrence?.title === "Agenda new event",
              then: () => {
                  check(!!test.rowButton("Agenda new event", 10, 12), "the new row")
                  check(test.calendar.selectedKey === test.agenda.selectedOccurrence?.key, "selected key")
              } },
            // Hidden calendar: position and selection stay while another calendar's rows go.
            { what: "select Offsite venue visit on the 13th",
              until: () => {
                  if (test.agenda.topDate.getDate() !== 13) { test.click(test.miniDay(13, 10)); return false }
                  const row = test.rowVisible("Offsite venue visit", 10, 13)
                  if (!row) return false
                  test.click(row)
                  return test.agenda.selectedOccurrence?.title === "Offsite venue visit"
              },
              then: () => {
                  test.keepKey = test.calendar.selectedKey
                  test.keepDay = test.agenda.dayNumber(test.agenda.topDate)
                  test.keepY = test.screenY(test.rowButton("Ferrous Days", 10, 13))
                  test.calendar.openGroups = test.calendar.accounts.map(a => a.key)
                  test.mark = Date.now()
              } },
            { what: "the Personal calendar is hidden in the sidebar",
              until: () => Date.now() - test.mark > 300
                  && !!find(test.sidebar(), i => i.text === "Show Personal in the calendar" && test.shown(i)),
              then: () => {
                  const box = find(test.sidebar(), i => i.text === "Show Personal in the calendar")
                  test.click(box)
              } },
            { what: "hiding a calendar keeps the position and the selection",
              until: () => !test.agenda.events.some(e => e.title === "Cinema with Dalia"),
              then: () => {
                  check(test.calendar.selectedKey === test.keepKey, "selection kept")
                  check(test.agenda.dayNumber(test.agenda.topDate) === test.keepDay, "top day kept")
                  check(Math.abs(test.screenY(test.rowButton("Ferrous Days", 10, 13)) - test.keepY) < 1.5,
                      "anchor row y kept: " + test.screenY(test.rowButton("Ferrous Days", 10, 13)) + " vs " + test.keepY)
              } },
            { what: "Personal shows again",
              until: () => !!find(test.sidebar(), i => i.text === "Show Personal in the calendar" && test.shown(i)),
              then: () => {
                  const box = find(test.sidebar(), i => i.text === "Show Personal in the calendar")
                  test.click(box)
              } },
            { what: "hidden events return",
              until: () => test.agenda.events.some(e => e.title === "Cinema with Dalia") },
            // Scope: an account from the shared switcher keeps the selected event in it.
            { what: "select Call with the landlord",
              until: () => {
                  if (test.agenda.topDate.getDate() !== 12 || test.agenda.topDate.getMonth() !== 10) {
                      test.click(test.toolbarButton("Today"))
                      return false
                  }
                  if (test.agenda.selectedOccurrence?.title === "Call with the landlord") return true
                  const row = test.rowVisible("Call with the landlord", 10, 12)
                  return row ? (test.click(row), false) : false
              },
              then: () => {
                  test.keepKey = test.calendar.selectedKey
                  test.keepDay = test.agenda.dayNumber(test.agenda.topDate)
                  test.keepY = test.screenY(test.rowButton("Dalia’s birthday", 10, 12))
                  test.keepScope = test.calendar.accounts[0].name
              } },
            { what: "the account menu opens",
              until: () => {
                  if (test.menuItem(test.keepScope)) return true
                  if (!test.clickMark) {
                      const switcher = find(test.sidebar(), i => i.objectName === "accountSwitcher" && test.shown(i))
                      if (switcher && test.click(switcher)) test.clickMark = 1
                  }
                  return false
              },
              then: () => { test.clickMark = 0 } },
            { what: "choose Gmail",
              until: () => {
                  if (!test.clickMark) {
                      const item = test.menuItem(test.keepScope)
                      if (item && test.click(item)) test.clickMark = 1
                      return false
                  }
                  return test.calendar.scope === test.calendar.accounts[0].key
                      && !test.agenda.events.some(e => e.title === "Product sync")
              },
              then: () => {
                  test.clickMark = 0
                  check(test.calendar.selectedKey === test.keepKey, "scope keeps the selection")
                  check(test.agenda.dayNumber(test.agenda.topDate) === test.keepDay, "scope keeps the top day")
                  check(Math.abs(test.screenY(test.rowButton("Dalia’s birthday", 10, 12)) - test.keepY) < 1.5,
                      "scope keeps the top row y")
              } },
            { what: "the account menu opens again",
              until: () => {
                  if (test.menuItem("All accounts")) return true
                  if (!test.clickMark) {
                      const switcher = find(test.sidebar(), i => i.objectName === "accountSwitcher" && test.shown(i))
                      if (switcher && test.click(switcher)) test.clickMark = 1
                  }
                  return false
              },
              then: () => { test.clickMark = 0 } },
            { what: "the scope returns to All accounts",
              until: () => {
                  if (!test.clickMark) {
                      const item = test.menuItem("All accounts")
                      if (item && test.click(item)) test.clickMark = 1
                      return false
                  }
                  return test.calendar.scope === "" && test.agenda.events.some(e => e.title === "Product sync")
              },
              then: () => { test.clickMark = 0 } },
            // A reload keeps the scroll position and the selection.
            { what: "reload starts",
              then: () => {
                  test.keepKey = test.calendar.selectedKey
                  test.keepDay = test.agenda.dayNumber(test.agenda.topDate)
                  test.keepY = test.screenY(test.rowButton("Call with the landlord", 10, 12))
                  test.beforeRevision = test.agenda.revision
                  test.calendar.reload()
              } },
            { what: "reload keeps position",
              until: () => test.agenda.revision > test.beforeRevision && Object.keys(test.agenda.loadingChunks).length === 0,
              then: () => {
                  check(test.calendar.selectedKey === test.keepKey, "reload keeps the selection")
                  check(test.agenda.dayNumber(test.agenda.topDate) === test.keepDay, "reload keeps the top day")
                  check(Math.abs(test.screenY(test.rowButton("Call with the landlord", 10, 12)) - test.keepY) < 1.5,
                      "reload keeps the row y")
              } },
            { what: "a reload during a scroll keeps the anchor and selection", until: () => {
                  if (!test.watching) {
                      test.beforeRevision = test.agenda.revision
                      test.reloadTick = 0
                      test.startWatch()
                      test.calendar.reload()
                  }
                  if (test.reloadTick < 6) {
                      test.reloadTick++
                      test.notch(-120)
                      return false
                  }
                  return test.agenda.revision > test.beforeRevision
                      && Object.keys(test.agenda.loadingChunks).length === 0 && !test.agenda.nextActive
              },
              then: () => {
                  test.stopWatch()
                  check(test.calendar.selectedKey === test.keepKey, "reload during a scroll keeps the selection")
                  check(test.agenda.opened && test.agenda.rows.length > 0, "the rows stay")
              } },
            // A narrow window: the list takes the width and a click opens the existing card.
            { what: "a narrow window uses one list and the card",
              until: () => {
                  if (!test.narrowed) {
                      test.main.width = 600
                      test.narrowed = true
                      return false
                  }
                  if (test.calendar.viewMode !== "agenda") {
                      if (!test.main.active) { test.main.requestActivate(); return false }
                      test.key(Qt.Key_A)
                      return false
                  }
                  return test.agenda.opened && !test.calendar.agendaWide
              },
              then: () => {
                  check(test.calendar.eventPane === null, "no details pane on a narrow page")
                  check(Math.round(test.agenda.width) === Math.round(test.calendar.stageWidth),
                      "the list takes the width: " + test.agenda.width + " of " + test.calendar.stageWidth)
                  test.click(test.toolbarButton("Today"))
              } },
            { what: "a click opens the existing details card",
              until: () => {
                  if (test.agenda.topDate.getDate() !== 12) return false
                  if (!test.clickMark) {
                      const row = test.rowVisible("Call with the landlord", 10, 12)
                      if (row && test.click(row)) test.clickMark = 1
                      return false
                  }
                  return test.calendar.eventCard?.event?.title === "Call with the landlord"
              },
              then: () => {
                  test.clickMark = 0
                  check(test.calendar.eventCard.opened, "the card is open")
                  test.key(Qt.Key_Escape)
              } },
            { what: "the card closes back to the list",
              until: () => test.calendar.eventCard === null && !test.calendar.creating },
            { what: "the window is wide again", until: () => {
                  if (!test.widened) {
                      test.main.width = 1280
                      test.widened = true
                      return false
                  }
                  return test.calendar.agendaWide && test.agenda.opened
              } },
            // The chosen view is kept between runs; an unknown value starts on the default.
            { what: "the saved view is written", until: () => {
                  if (!test.mark) test.mark = Date.now()
                  return Date.now() - test.mark > 800
              } },
            { what: "the window closes", until: () => {
                  mainLoader.active = false
                  return test.main === null
              } },
            { what: "a new window opens on Agenda", until: () => {
                  if (!mainLoader.active) {
                      test.calendar = null
                      test.agenda = null
                      test.list = null
                      test.started = false
                      test.mark = 0
                      test.narrowed = false
                      test.widened = false
                      mainLoader.active = true
                      return false
                  }
                  if (!test.main) return false
                  test.main.width = 1280
                  test.main.height = 800
                  if (!test.main.mailReady) return false
                  if (!test.started) {
                      test.main.showWorkspace(true)
                      test.started = true
                      return false
                  }
                  test.openMonthAndState()
                  return test.main.displayingCalendar && !!test.calendar?.week?.startDate
                      && !!test.calendar.defaultCalendar
              },
              then: () => {
                  check(test.calendar.viewMode === "agenda", "the view stays Agenda: " + test.calendar.viewMode)
              } },
            { what: "the saved Agenda opens on today with the list focused", until: () => test.agenda.opened
                  && test.agenda.topDate.getDate() === 12 && test.agenda.topDate.getMonth() === 10
                  && test.list.activeFocus,
              then: () => {
                  check(test.main.activeFocusItem === test.list, "Agenda opens with focus on its list")
                  check(test.agenda.selectedOccurrence?.title === "Product sync",
                      "Agenda opens on the running or next timed event: " + test.agenda.selectedOccurrence?.title)
              } },
            { what: "a far jump of five months ahead keeps the old place until loaded", then: () => {
                  const before = test.agenda.topDate.getTime()
                  test.agenda.scrollToDay(new Date(2027, 3, 12, 12))
                  check(test.agenda.opened && test.agenda.rows.length > 0, "the old rows stay during the far jump")
                  check(test.agenda.topDate.getTime() === before, "the top day waits for the target chunks")
              } },
            { what: "the far jump lands on April 2027", until: () =>
                  test.agenda.topDate.getFullYear() === 2027 && test.agenda.topDate.getMonth() === 3
                  && test.agenda.topDate.getDate() === 12 && !test.agenda.nextActive && test.agenda.opened,
              then: () => {
                  check(test.agenda.rows.length > 0, "the April rows show")
                  test.agenda.scrollToDay(new Date(2026, 10, 12, 12))
                  check(test.agenda.opened && test.agenda.rows.length > 0, "the old rows stay on the jump back")
              } },
            { what: "the far jump back lands on Today", until: () =>
                  test.agenda.topDate.getFullYear() === 2026 && test.agenda.topDate.getMonth() === 10
                  && test.agenda.topDate.getDate() === 12 && !test.agenda.nextActive
                  && test.agenda.rows.some(r => r.occurrence?.title === "Dalia’s birthday") },
            { what: "the stored view is made unknown", until: () => {
                  mainLoader.active = false
                  return test.main === null
              },
              then: () => {
                  calendarSettings.setValue("wideViewMode", "bogus")
                  calendarSettings.setValue("compactViewMode", "bogus")
                  calendarSettings.sync()
              } },
            { what: "the default view is Week", until: () => {
                  if (!mainLoader.active) {
                      test.calendar = null
                      test.agenda = null
                      test.list = null
                      test.started = false
                      mainLoader.active = true
                      return false
                  }
                  if (!test.main) return false
                  test.main.width = 1280
                  test.main.height = 800
                  if (!test.main.mailReady) return false
                  if (!test.started) {
                      test.main.showWorkspace(true)
                      test.started = true
                      return false
                  }
                  test.openMonthAndState()
                  return test.main.displayingCalendar && !!test.calendar?.week?.startDate
              },
              then: () => {
                  check(test.calendar.viewMode === "week", "an unknown value gives Week: " + test.calendar.viewMode)
              } },
            { what: "the window closes for the generated events", until: () => {
                  if (mainLoader.active) { mainLoader.active = false; return false }
                  return test.main === null
              } },
            { what: "the generated 500 event page opens Agenda", until: () => {
                  if (!bigLoader.active) { bigLoader.active = true; return false }
                  const page = bigLoader.item
                  if (!page) return false
                  test.bigPage = page
                  if (!page.ready || !page.week?.startDate || !page.defaultCalendar) return false
                  if (page.viewMode !== "agenda") { page.changeView("agenda"); return false }
                  test.bigAgenda = find(page, i => i.objectName === "calendarAgenda")
                  test.bigList = test.bigAgenda ? find(test.bigAgenda, i => i.objectName === "calendarAgendaList") : null
                  return !!test.bigAgenda?.opened && test.bigAgenda.rows.length >= 500
                      && test.bigAgenda.events.length === 500 && test.bigAgenda.eventRows.length === 500
                      && Object.keys(test.bigAgenda.loadingChunks).length === 0 && !test.bigAgenda.nextActive
              },
              then: () => {
                  check(test.bigAgenda.events.length === 500, "500 generated events: " + test.bigAgenda.events.length)
                  check(test.bigAgenda.eventRows.length === 500, "500 event rows: " + test.bigAgenda.eventRows.length)
                  check(test.bigList.contentHeight === test.bigAgenda.prefix[test.bigAgenda.rows.length],
                      "the content height is the exact prefix sum")
                  check(test.bigAgenda.slots.length > 0 && test.bigAgenda.slots.length < 60,
                      "a small fixed pool: " + test.bigAgenda.slots.length)
                  test.bigPool = test.bigAgenda.slots.length
              } },
            { what: "the 500 event list scrolls with a fixed pool and selects the last event", then: () => {
                  const before = test.bigList.contentY
                  for (let i = 0; i < 12; ++i)
                      input.mouseWheel(test.bigList, test.bigList.width / 2, test.bigList.height / 2,
                          Qt.NoButton, Qt.NoModifier, 0, -120, -1)
                  check(test.bigList.contentY > before, "the wheel scrolls the 500 event list")
                  check(test.bigAgenda.slots.length === test.bigPool,
                      "the pool stays fixed while scrolling: " + test.bigAgenda.slots.length + " vs " + test.bigPool)
                  test.bigAgenda.focusList()
                  test.key(Qt.Key_End)
              } },
            { what: "the last generated event is selected and visible", until: () =>
                  test.bigAgenda.selectedOccurrence?.title === "Generated event 500",
              then: () => {
                  check(!!find(test.bigAgenda, i => i.objectName === "agendaEventRow" && i.visible
                      && i.occurrence?.title === "Generated event 500"), "the last generated row is in view")
                  check(test.bigAgenda.slots.length === test.bigPool,
                      "the pool stays fixed at the end: " + test.bigAgenda.slots.length)
                  check(test.bigList.contentHeight === test.bigAgenda.prefix[test.bigAgenda.rows.length],
                      "the content height stays the prefix sum")
              } }
        ]
    }
}
