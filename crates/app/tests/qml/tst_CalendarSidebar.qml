import QtCore
import QtQuick
import QtTest
import QtQuick.Templates as T
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. The wide calendar and mail sidebars share one layout and one
// sidebar: the Mail | Calendar switch opens and closes the calendar, the rail stays hidden in both
// while the sidebar is open, the band, account switcher, switch and foot keep the same geometry,
// the calendar sidebar collapses and opens with L, chooses an account shared with mail, opens
// Settings and returns to its foot's Settings button, and creates a new event from its band.
Item {
    id: test
    readonly property bool busy: driver.busy
    readonly property var overlay: T.Overlay.overlay
    readonly property var main: mainLoader.item
    property var shell: null
    property var calendarLoader: null
    property var calendar: null
    property string mailGeometry: ""
    property string mailSidebarBox: ""
    property real targetAccount: -1
    property string targetName: ""
    property double mark: 0
    // macOS cocoa leaves buttons out of the Tab chain: the Tab order runs offscreen (see tools/hb.py).
    property bool tabbed: false

    function check(ok, what) { if (!ok) console.error("FAIL: " + what) }
    function find(item, match) {
        if (!item) return null
        if (match(item)) return item
        for (const c of item.children ?? []) {
            const hit = find(c, match)
            if (hit) return hit
        }
        return null
    }
    function shown(item) {
        if (!item || !item.visible || item.opacity === 0 || item.enabled === false) return false
        for (let p = item.parent; p; p = p.parent) {
            if (!p.visible || p.opacity === 0) return false
            if (p.enabled === false && p !== test.Window.window?.contentItem) return false
        }
        return true
    }
    function findShown(item, match) {
        if (!item) return null
        for (const c of item.children ?? []) {
            if (!shown(c)) continue
            if (match(c)) return c
            const hit = findShown(c, match)
            if (hit) return hit
        }
        return null
    }
    function inside(item, ancestor) {
        for (let p = item; p; p = p.parent) if (p === ancestor) return true
        return false
    }
    function shellOf() {
        return find(main.contentItem, c => c.item?.listPane !== undefined && c.item?.compose !== undefined)?.item ?? null
    }
    function mailSidebar() {
        return findShown(main.contentItem, c => c.standalone === true && c.mailboxActivated !== undefined && c.text === undefined) ?? null
    }
    function calendarSidebar() {
        return findShown(main.contentItem, c => c.objectName === "calendarWeekSidebar")
    }
    function menuItem(text) {
        for (const layer of [test.overlay, probe.overlay]) {
            const item = findShown(layer, c => c.triggered !== undefined && c.text === text)
            if (item) return item
        }
        return null
    }
    function box(item) {
        const r = item.mapToItem(main.contentItem, 0, 0, item.width, item.height)
        return [Math.round(r.x), Math.round(r.y), Math.round(r.width), Math.round(r.height)].join(",")
    }
    function partBox(sidebar, name) {
        const item = findShown(sidebar, c => c.objectName === name)
        return item ? box(item) : ""
    }
    function sharedBoxes(sidebar) {
        return [partBox(sidebar, "sidebarBand"), partBox(sidebar, "accountSwitcher"),
            partBox(sidebar, "workspaceSwitch"), partBox(sidebar, "sidebarFoot")].join(";")
    }
    function click(item) {
        check(item !== null && item !== undefined, "a control to click")
        if (item) events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    function key(value, modifiers = Qt.NoModifier) { events.keyClick(value, modifiers, -1) }
    function railShown() { return findShown(main.contentItem, c => c.objectName === "railMail") !== null }
    function option(sidebar, name) {
        return findShown(sidebar, c => c.objectName === name)
    }
    function since(ms) { return Date.now() - mark > ms }
    function thumbOn(segmented, option) {
        const thumb = find(segmented, c => c.objectName === "thumb")
        return !!thumb && !!option && thumb.visible && thumb.width > 0
            && Math.abs(thumb.x - option.x) < 0.51 && Math.abs(thumb.width - option.width) < 0.51
    }
    function rangeView() {
        return test.calendar ? find(test.calendar, c => c.reservedLanes !== undefined
            && c.laneHeight !== undefined && c.laneRow !== undefined) : null
    }

    Settings { id: look; location: AppInfo.settingsFile; category: "appearance" }
    Loader { id: mainLoader; active: false; sourceComponent: Main {} }
    Component.onCompleted: {
        look.setValue("layout", "classic")
        look.sync()
        mainLoader.active = true
    }
    Item { id: probe; parent: test.main ? test.main.contentItem : null; readonly property var overlay: T.Overlay.overlay }
    TestEvent { id: events }
    onBusyChanged: if (!busy) {
        if (shell) shell.compose.quitting = true
        if (main) main.close()
    }

    StepDriver {
        id: driver
        windows: test.main ? [main] : []
        interval: 35
        timeout: 12000
        steps: [
            { what: "the mail window opens",
              until: () => {
                  test.shell = test.shell ?? test.shellOf()
                  test.calendarLoader = test.calendarLoader ?? find(main.contentItem, c => c.objectName === "calendarLoader")
                  return main.opened && main.visible && test.shell !== null && !!test.calendarLoader && test.shell.mailboxChosen
                      && test.shell.nav.accounts.length > 0 && test.shell.threads.threadCount > 0
                      && test.shell.listPane.listView.count > 0
              },
              then: () => {
                  main.width = 1280
                  main.height = 800
                  test.shell.sidebarExpanded = true
                  test.shell.openAccounts = {}
                  test.shell.go(-1, "inbox", "")
              } },
            { what: "the mail sidebar stands alone",
              until: () => test.shell.docked && test.shell.standaloneSidebar && test.shell.sidebarExpanded
                  && test.mailSidebar() !== null && !test.railShown()
                  && test.option(test.mailSidebar(), "workspaceMail")?.Accessible.checked,
              then: () => {
                  test.mailGeometry = test.sharedBoxes(test.mailSidebar())
                  test.mailSidebarBox = test.box(test.mailSidebar())
                  check(test.mailGeometry.split(";").every(p => p !== ""), "the mail sidebar's shared parts are on screen")
                  main.requestActivate()
                  test.findShown(test.shell, c => c.objectName === "sidebarResizer")?.forceActiveFocus(Qt.TabFocusReason)
              } },
            // The calendar sidebar takes the width the person gave the mail sidebar.
            { what: "the mail sidebar resizer has the focus",
              until: () => main.active && main.activeFocusItem?.objectName === "sidebarResizer",
              then: () => {
                  test.key(Qt.Key_Right)
                  test.key(Qt.Key_Right)
              } },
            { what: "the mail sidebar is wider",
              until: () => test.shell.sidebarWidth > Theme.sidebarWidth
                  && test.shell.sidebarShownWidth === test.shell.sidebarWidth,
              then: () => {
                  test.mailGeometry = test.sharedBoxes(test.mailSidebar())
                  test.mailSidebarBox = test.box(test.mailSidebar())
                  test.click(test.option(test.mailSidebar(), "workspaceCalendar"))
              } },
            { what: "the switch opens the calendar in the same sidebar layout",
              until: () => main.displayingCalendar && test.calendarLoader.item?.week?.startDate !== undefined
                  && test.calendarSidebar() !== null && !test.railShown(),
              then: () => {
                  test.calendar = test.calendarLoader.item
                  check(test.sharedBoxes(test.calendarSidebar()) === test.mailGeometry,
                        "shared sidebar geometry changed: mail " + test.mailGeometry + ", calendar " + test.sharedBoxes(test.calendarSidebar()))
                  check(test.box(test.calendarSidebar()) === test.mailSidebarBox, "the calendar sidebar width or place changed")
                  check(test.option(test.calendarSidebar(), "workspaceCalendar")?.Accessible.checked, "the switch shows Calendar chosen")
                  check(test.option(test.calendarSidebar(), "workspaceMail")?.Accessible.checked === false, "the switch hides Mail")
                  test.mark = Date.now()
              } },
            // The real asynchronous Main path: the Repeater of each switch made its items after
            // the control's count, and each thumb still sits on its selected option.
            { what: "the switches show their thumbs on the selected options",
              until: () => {
                  const workspace = test.findShown(test.calendarSidebar(), c => c.objectName === "workspaceSwitch")
                  const view = test.findShown(test.calendar, c => c.objectName === "calendarViewMode")
                  if (!workspace || !view) return false
                  const workspaceOption = test.find(workspace, c => c.objectName === "workspaceCalendar")
                  const weekOption = test.find(view, c => c.text === "Week" && c.Accessible.role === Accessible.RadioButton)
                  return test.thumbOn(workspace, workspaceOption) && test.thumbOn(view, weekOption)
              },
              then: () => {
                  const workspace = test.findShown(test.calendarSidebar(), c => c.objectName === "workspaceSwitch")
                  const view = test.findShown(test.calendar, c => c.objectName === "calendarViewMode")
                  const workspaceOption = test.find(workspace, c => c.objectName === "workspaceCalendar")
                  const weekOption = test.find(view, c => c.text === "Week" && c.Accessible.role === Accessible.RadioButton)
                  check(test.thumbOn(workspace, workspaceOption), "the workspace switch's thumb sits on Calendar")
                  check(test.thumbOn(view, weekOption), "the Week switch's thumb sits on Week")
              } },
            { what: "the all-day lane settles to its two rows",
              until: () => {
                  const range = test.rangeView()
                  if (!range || !range.front) return false
                  const lanes = range.front.lanes
                  return lanes >= 2 && range.reservedLanes === Math.min(lanes, 3)
                      && Math.abs(range.laneHeight - (Math.min(lanes, 3) * range.laneRow + 6)) < 0.01
              },
              then: () => {
                  const range = test.rangeView()
                  const lanes = Math.min(range.front.lanes, 3)
                  check(range.laneHeight === lanes * range.laneRow + 6,
                        "the all-day lane keeps room for every row: " + range.laneHeight + " for " + lanes + " lanes")
              } },
            { what: "the calendar window is active for keys",
              until: () => main.active && test.since(150),
              then: () => {
                  test.findShown(test.calendarSidebar(), c => c.objectName === "accountSwitcher").forceActiveFocus(Qt.TabFocusReason)
                  test.key(Qt.Key_Tab)
              } },
            // Tab keeps the sidebar order: switcher → the selected switch option → the month.
            // macOS cocoa skips buttons on Tab and lands in the search field; offscreen checks it.
            { what: "Tab from the switcher reaches the switch",
              until: () => main.activeFocusItem?.objectName === "workspaceCalendar"
                  || main.activeFocusItem?.cursorPosition !== undefined,
              then: () => {
                  test.tabbed = main.activeFocusItem?.objectName === "workspaceCalendar"
                  if (test.tabbed) test.key(Qt.Key_Tab)
              } },
            { what: "Tab from the switch reaches the month",
              until: () => !test.tabbed || main.activeFocusItem?.text === "Previous month",
              then: () => { if (test.tabbed) test.key(Qt.Key_Tab) } },
            { what: "Tab reaches Next month",
              until: () => !test.tabbed || main.activeFocusItem?.text === "Next month",
              then: () => {
                  test.findShown(test.calendarSidebar(), c => c.objectName === "accountSwitcher").forceActiveFocus(Qt.TabFocusReason)
              } },
            { what: "the switcher has the focus for Esc",
              until: () => main.activeFocusItem?.objectName === "accountSwitcher",
              then: () => test.key(Qt.Key_Escape) },
            // Esc leaves the sidebar for the calendar, as it leaves the mail sidebar for the list.
            { what: "Esc moves the focus to the calendar",
              until: () => main.activeFocusItem?.text === "Today",
              then: () => test.key(Qt.Key_F6) },
            { what: "F6 returns to the sidebar",
              until: () => main.activeFocusItem?.objectName === "calendarSidebarCreate",
              then: () => test.key(Qt.Key_F6) },
            { what: "F6 goes to the calendar again",
              until: () => main.activeFocusItem?.text === "Today",
              then: () => test.key(Qt.Key_F6, Qt.ShiftModifier) },
            { what: "Shift F6 returns to the sidebar",
              until: () => main.activeFocusItem?.objectName === "calendarSidebarCreate",
              then: () => {
                  test.findShown(test.calendarSidebar(), c => c.objectName === "accountSwitcher").forceActiveFocus(Qt.TabFocusReason)
                  test.key(Qt.Key_L)
              } },
            // L collapses the calendar sidebar to the rail and opens it again.
            { what: "L collapses the calendar sidebar",
              until: () => !test.calendar.sidebarExpanded && test.railShown()
                  && test.calendar.contentLeft === 0,
              then: () => {
                  check(main.activeFocusItem?.objectName === "workspaceToggle", "the collapse moves the focus to the rail's toggle")
                  test.key(Qt.Key_L)
              } },
            { what: "L opens the calendar sidebar again",
              until: () => test.calendar.sidebarExpanded && test.calendar.standaloneSidebar
                  && !test.railShown() && test.calendarSidebar() !== null,
              then: () => {
                  check(main.activeFocusItem?.objectName === "workspaceToggle"
                        && test.inside(main.activeFocusItem, test.calendarSidebar()),
                        "expanding moves the focus to the sidebar's collapse button")
                  check(test.sharedBoxes(test.calendarSidebar()) === test.mailGeometry, "the sidebar moved on open")
                  test.click(test.findShown(test.calendarSidebar(), c => c.objectName === "workspaceSettings"))
              } },
            // Settings opened from the calendar foot returns the focus to that button.
            { what: "Settings opens from the calendar foot",
              until: () => main.settingsOpen,
              then: () => test.key(Qt.Key_Escape) },
            { what: "Settings closes back to the calendar foot",
              until: () => !main.settingsOpen && main.displayingCalendar && !test.railShown()
                  && main.activeFocusItem?.objectName === "workspaceSettings",
              then: () => {
                  check(test.inside(main.activeFocusItem, test.calendarSidebar()), "the focus returned to the calendar foot")
                  test.click(test.findShown(test.calendarSidebar(), c => c.objectName === "calendarSidebarCreate"))
              } },
            { what: "New event opens the quick create card",
              until: () => test.findShown(main.contentItem, c => c.objectName === "calendarDraftTitle") !== null,
              then: () => test.key(Qt.Key_Escape) },
            { what: "Esc closes the new event card",
              until: () => test.findShown(main.contentItem, c => c.objectName === "calendarDraftTitle") === null,
              then: () => {
                  test.targetAccount = test.shell.nav.accounts[Math.min(1, test.shell.nav.accounts.length - 1)].id
                  test.targetName = test.shell.nav.accounts[Math.min(1, test.shell.nav.accounts.length - 1)].name
                  test.click(test.findShown(test.calendarSidebar(), c => c.objectName === "accountSwitcher"))
              } },
            { what: "the account menu opens in the calendar",
              until: () => test.menuItem(test.targetName) !== null,
              then: () => test.click(test.menuItem(test.targetName)) },
            { what: "the account chosen in the calendar is the shared choice",
              until: () => test.shell.scope === test.targetAccount && test.calendar.scope === "a:" + test.targetAccount
                  && test.menuItem(test.targetName) === null,
              then: () => {
                  const switcher = test.findShown(test.calendarSidebar(), c => c.objectName === "accountSwitcher")
                  check(test.findShown(switcher, c => c.text === test.targetName) !== null, "the calendar switcher names the account")
                  check(test.sharedBoxes(test.calendarSidebar()) === test.mailGeometry, "the sidebar moved after a choice")
                  test.click(test.option(test.calendarSidebar(), "workspaceMail"))
              } },
            { what: "Mail shows the same account and the same sidebar",
              until: () => !main.calendarOpen && !main.displayingCalendar && test.shell.visible
                  && test.mailSidebar() !== null && !test.railShown()
                  && test.shell.scope === test.targetAccount,
              then: () => {
                  const switcher = test.findShown(test.mailSidebar(), c => c.objectName === "accountSwitcher")
                  check(test.findShown(switcher, c => c.text === test.targetName) !== null, "the mail switcher names the shared account")
                  check(test.option(test.mailSidebar(), "workspaceMail")?.Accessible.checked, "the switch shows Mail chosen")
                  check(test.sharedBoxes(test.mailSidebar()) === test.mailGeometry, "the mail sidebar moved")
                  test.click(test.option(test.mailSidebar(), "workspaceCalendar"))
              } },
            { what: "Calendar returns with the shared account",
              until: () => main.displayingCalendar && test.calendar.activePage
                  && test.calendarSidebar() !== null && !test.railShown()
                  && test.calendar.scope === "a:" + test.targetAccount,
              then: () => {
                  const switcher = test.findShown(test.calendarSidebar(), c => c.objectName === "accountSwitcher")
                  check(test.findShown(switcher, c => c.text === test.targetName) !== null, "the calendar keeps the shared account")
                  test.mark = Date.now()
              } },
            { what: "the calendar account switcher is ready",
              until: () => test.since(150) && test.findShown(test.calendarSidebar(),
                  c => c.objectName === "accountSwitcher") !== null,
              then: () => test.click(test.findShown(test.calendarSidebar(), c => c.objectName === "accountSwitcher")) },
            { what: "the account menu opens again",
              until: () => test.menuItem("All accounts") !== null,
              then: () => test.click(test.menuItem("All accounts")) },
            { what: "the switch closes back to Mail",
              until: () => test.shell.scope === -1 && test.calendar.scope === ""
                  && test.menuItem("All accounts") === null,
              then: () => {
                  test.click(test.option(test.calendarSidebar(), "workspaceMail"))
              } },
            { what: "Mail is back with the mail sidebar",
              until: () => !main.calendarOpen && !main.displayingCalendar && test.shell.visible
                  && test.mailSidebar() !== null && !test.railShown(),
              then: () => {
                  check(test.sharedBoxes(test.mailSidebar()) === test.mailGeometry, "the mail sidebar moved after returning")
                  check(test.option(test.mailSidebar(), "workspaceMail")?.Accessible.checked, "the switch shows Mail chosen")
                  test.shell.sidebarWidth = Theme.sidebarWidth
              } }
        ]
    }
}
