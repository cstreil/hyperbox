import QtQuick
import QtTest
import QtQuick.Templates as T
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. The standalone sidebar in the wide mail window (the single
// navigation column while the rail is hidden): the account switcher menu with counts and a
// problem on the menu and on the closed row, choosing an account and going back to All accounts,
// the Mail | Calendar switch and back, collapsing to the rail and opening again, the F6 focus
// order, a thread dropped on a folder, and one account with no menu.
Item {
    id: test
    width: 1280
    height: 800
    readonly property bool busy: driver.busy

    readonly property var overlay: T.Overlay.overlay
    property var shell: null
    property bool mainPhase: false
    property var work: null
    property var calendarLoader: null
    property var dragged: -1
    property int threadCount: 0
    property int singleRequested: 0
    property double settle: 0

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    // The first item under `item` for which `match` is true (hidden items too).
    function find(item, match) {
        if (!item) return null
        if (match(item)) return item
        for (const c of item.children ?? []) {
            const found = find(c, match)
            if (found) return found
        }
        return null
    }
    // Shown on screen: itself and every ancestor visible, opaque and enabled.
    function shown(item) {
        if (!item || !item.visible || item.opacity === 0 || item.enabled === false) return false
        for (let p = item.parent; p; p = p.parent) {
            if (!p.visible || p.opacity === 0) return false
            if (p.enabled === false && p !== test.Window.window?.contentItem) return false
        }
        return true
    }
    function findShown(item, match) {
        if (!item || !item.visible) return null
        for (const c of item.children ?? []) {
            if (!shown(c)) continue
            if (match(c)) return c
            const found = findShown(c, match)
            if (found) return found
        }
        return null
    }
    function switcherOf(sidebar) {
        return find(sidebar, c => c.objectName === "accountSwitcher")
    }
    function menuItem(text) {
        for (const layer of [test.overlay, mainProbe.overlay]) {
            const item = findShown(layer, c => c.triggered !== undefined && c.text === text)
            if (item) return item
        }
        return null
    }
    function press(item) {
        check(item !== null && item !== undefined, "a control to press")
        if (item) events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    function shellOf() {
        return find(main.contentItem, c => c.item?.listPane !== undefined && c.item?.compose !== undefined)?.item ?? null
    }
    function sidebarOf() {
        return find(shell, c => c.standalone === true && c.mailboxActivated !== undefined)
    }
    function calendarSidebar() {
        return findShown(main.contentItem, c => c.objectName === "calendarWeekSidebar")
    }
    function railMail() { return find(main.contentItem, c => c.objectName === "railMail") }
    function sidebarSwitcher() { return switcherOf(sidebarOf()) }
    function control(item, text) {
        return findShown(item, c => c.clicked !== undefined && c.text === text)
    }
    function place(account, key, folder) {
        return findShown(shell, c => c.place && c.place.account === account && c.place.key === key && c.place.folder === folder)
    }
    function key(value, modifiers = Qt.NoModifier) { events.keyClick(value, modifiers, -1) }
    TestEvent { id: events }

    readonly property var fakeAccounts: [
        { id: 41, name: "Gmail", tone: 1, address: "gmail@example.com", new: 4, unread: 7, open: true,
          rows: [{ key: "inbox", folder: "", label: "Inbox", icon: "inbox", depth: 0, count: 4 },
                 { key: "", folder: "Travel", label: "Travel", icon: "folder", depth: 0, count: 0 }] },
        { id: 42, name: "Work", tone: 2, address: "work@example.com", new: 0, unread: 3, health: "signIn",
          healthText: "Sign-in expired", open: true,
          rows: [{ key: "inbox", folder: "", label: "Inbox", icon: "inbox", depth: 0, count: 0 },
                 { key: "", folder: "Clients", label: "Clients", icon: "folder", depth: 0, count: 0 }] }
    ]
    readonly property var singleAccount: [
        { id: 51, name: "Solo", tone: 3, address: "solo@example.com", new: 2, unread: 2, open: true,
          rows: [{ key: "inbox", folder: "", label: "Inbox", icon: "inbox", depth: 0, count: 2 }] }
    ]

    // The standalone sidebar alone: the switcher menu, counts, a problem, and one account.
    Sidebar {
        id: fakeBar
        visible: true
        x: 0
        width: Theme.sidebarWidth
        height: test.height
        standalone: true
        selectedAccount: -1
        selectedKey: "inbox"
        accounts: test.fakeAccounts
        onAccountRequested: index => {
            selectedAccount = index < 0 ? -1 : test.fakeAccounts[index].id
        }
    }
    Sidebar {
        id: singleBar
        visible: false
        x: 260
        width: Theme.sidebarWidth
        height: test.height
        standalone: true
        selectedAccount: 51
        selectedKey: "inbox"
        accounts: test.singleAccount
        onAccountRequested: index => test.singleRequested++
    }

    Main { id: main }
    Item {
        id: mainProbe
        parent: main ? main.contentItem : null
        readonly property var overlay: T.Overlay.overlay
    }
    onBusyChanged: if (!busy) {
        if (shell) shell.compose.quitting = true
        main.close()
    }

    StepDriver {
        id: driver
        windows: test.mainPhase ? [main] : []
        interval: 25
        timeout: 5000
        steps: [
            { what: "two accounts, one with a problem",
              until: () => test.shown(fakeBar) && test.switcherOf(fakeBar) !== null,
              then: () => {
                  const switcher = test.switcherOf(fakeBar)
                  check(test.findShown(switcher, c => c.text === "All accounts") !== null, "the closed switcher names All accounts")
                  check(test.findShown(switcher, c => c.name === "alert") !== null, "the closed switcher shows the problem icon")
                  check(switcher.Accessible.name.includes("Sign-in expired"), "the closed switcher names the problem, got " + switcher.Accessible.name)
                  test.press(switcher)
              } },
            { what: "the menu lists counts, the problem and the shortcuts",
              until: () => test.menuItem("Gmail") !== null && test.menuItem("Work") !== null && test.menuItem("All accounts") !== null,
              then: () => {
                  check(test.menuItem("All accounts").objectName === "allAccountsItem", "the All accounts item")
                  check(test.menuItem("Gmail").meta === "4 new", "Gmail's new mail, got " + test.menuItem("Gmail").meta)
                  check(test.menuItem("Gmail").kbd !== "", "Gmail's shortcut")
                  check(test.menuItem("Work").meta === "Sign-in expired", "Work's problem text, got " + test.menuItem("Work").meta)
                  check(test.menuItem("Work").kbd !== "", "Work's shortcut")
                  test.press(test.menuItem("Gmail"))
              } },
            { what: "Gmail is chosen from the menu",
              until: () => fakeBar.selectedAccount === 41 && test.findShown(test.overlay, c => c.triggered !== undefined) === null,
              then: () => {
                  const switcher = test.switcherOf(fakeBar)
                  check(test.findShown(switcher, c => c.text === "Gmail") !== null, "the switcher shows Gmail")
                  check(test.findShown(switcher, c => c.name === "alert") !== null, "another account's problem stays on the closed switcher")
                  test.press(switcher)
              } },
            { what: "back to All accounts",
              until: () => test.menuItem("All accounts") !== null,
              then: () => test.press(test.menuItem("All accounts")) },
            { what: "All accounts is chosen",
              until: () => fakeBar.selectedAccount === -1 && test.findShown(test.overlay, c => c.triggered !== undefined) === null,
              then: () => {
                  check(test.findShown(test.switcherOf(fakeBar), c => c.text === "All accounts") !== null, "the switcher names All accounts again")
                  fakeBar.visible = false
                  singleBar.visible = true
              } },
            { what: "one account shows no menu",
              until: () => test.shown(singleBar) && test.switcherOf(singleBar) !== null,
              then: () => {
                  const switcher = test.switcherOf(singleBar)
                  check(singleBar.single, "the sidebar has one account")
                  check(test.findShown(switcher, c => c.text === "Solo") !== null, "the switcher names the only account")
                  check(test.findShown(switcher, c => c.name === "chevron-down") === null, "no menu chevron with one account")
                  check(switcher.focusPolicy === Qt.NoFocus, "the one-account switcher is no tab stop")
                  test.press(switcher)
                  test.settle = Date.now()
              } },
            { what: "no menu opens for one account",
              until: () => Date.now() - test.settle > 250,
              then: () => {
                  check(test.findShown(test.overlay, c => c.triggered !== undefined) === null, "no menu without a choice")
                  check(test.singleRequested === 0, "the one-account switcher asks for no choice")
                  singleBar.visible = false
                  test.mainPhase = true
              } },
            { what: "the real window opens the mail",
              until: () => main.visible && (test.shell = test.shell ?? test.shellOf()) !== null
                  && shell.nav.accounts.length === 3 && shell.threads.threadCount === 16
                  && shell.currentThread >= 0 && shell.listPane.listView.count > 0,
              then: () => {
                  main.width = 1280
                  main.height = 800
                  shell.sidebarExpanded = true
                  shell.openAccounts = {}
                  test.work = shell.nav.accounts.find(a => a.name === "Work")
                  test.calendarLoader = test.find(main.contentItem, c => c.objectName === "calendarLoader")
              } },
            { what: "the sidebar stands alone and hides the rail",
              until: () => shell.docked && shell.standaloneSidebar && shell.width === 1280
                  && test.shown(test.sidebarSwitcher()) && !test.shown(test.railMail()),
              then: () => {
                  check(!shell.railShown, "the shell hides the rail while the sidebar stands alone")
                  test.press(test.sidebarSwitcher())
              } },
            { what: "the account menu opens in the shell",
              until: () => test.menuItem("Work") !== null,
              then: () => test.press(test.menuItem("Work")) },
            { what: "Work's Inbox shows its folders and threads",
              until: () => shell.scope === test.work.id && shell.mailbox === "inbox" && shell.folder === ""
                  && !shell.threads.folderLoading && shell.localRead
                  && shell.listPane.listView.itemAtIndex(0) !== null
                  && test.place(test.work.id, "", "Clients/North") !== null,
              then: () => {
                  check(test.findShown(test.sidebarSwitcher(), c => c.text === "Work") !== null, "the switcher names Work")
                  const row = shell.listPane.listView.itemAtIndex(0)
                  const folder = test.place(test.work.id, "", "Clients/North")
                  test.dragged = shell.threads.threadId(0)
                  test.threadCount = shell.threads.threadCount
                  const from = row.mapToItem(main.contentItem, row.width / 2, row.height / 2)
                  const to = folder.mapToItem(main.contentItem, 90, 15)
                  events.mouseMove(main.contentItem, from.x, from.y, -1, Qt.NoButton, Qt.NoModifier)
                  events.mousePress(main.contentItem, from.x, from.y, Qt.LeftButton, Qt.NoModifier, -1)
                  for (let i = 1; i <= 20; ++i)
                      events.mouseMove(main.contentItem, from.x + (to.x - from.x) * i / 20,
                          from.y + (to.y - from.y) * i / 20, -1, Qt.LeftButton, Qt.NoModifier)
              } },
            { what: "the folder lights up",
              until: () => test.place(test.work.id, "", "Clients/North").dropTarget,
              then: () => {
                  const folder = test.place(test.work.id, "", "Clients/North")
                  const at = folder.mapToItem(main.contentItem, 90, 15)
                  events.mouseRelease(main.contentItem, at.x, at.y, Qt.LeftButton, Qt.NoModifier, -1)
              } },
            { what: "the drop moves the thread",
              until: () => shell.threads.rowOf(test.dragged) < 0 && shell.toast.message === "Moved to Clients/North",
              then: () => {
                  check(shell.threads.threadCount === test.threadCount - 1, "one thread left the Inbox")
                  shell.toast.dismiss()
                  test.press(test.sidebarSwitcher())
              } },
            { what: "the menu goes back to All accounts",
              until: () => test.menuItem("All accounts") !== null,
              then: () => test.press(test.menuItem("All accounts")) },
            { what: "All accounts again",
              until: () => shell.scope === -1 && shell.mailbox === "inbox" && shell.folder === ""
                  && test.shown(test.control(shell, "Unified Inbox")) && test.menuItem("All accounts") === null,
              then: () => {
                  check(test.findShown(test.sidebarSwitcher(), c => c.text === "All accounts") !== null, "the switcher names All accounts again")
                  test.press(test.control(shell, "Calendar"))
              } },
            { what: "the switch opens the calendar",
              until: () => main.calendarOpen && main.displayingCalendar && test.calendarLoader?.item?.week?.startDate
                  && test.calendarSidebar() !== null && test.shown(test.calendarSidebar())
                  && !test.shown(test.railMail()),
              then: () => {
                  check(!test.shown(test.railMail()), "the rail is hidden while the calendar sidebar stands alone")
                  const option = test.findShown(test.calendarSidebar(), c => c.objectName === "workspaceCalendar")
                  check(option !== null && option.Accessible.checked, "the switch shows Calendar chosen")
                  test.press(test.findShown(test.calendarSidebar(), c => c.objectName === "workspaceMail"))
              } },
            { what: "the switch returns to the mail sidebar",
              until: () => !main.calendarOpen && !main.displayingCalendar && shell.visible
                  && test.shown(test.sidebarSwitcher()) && !test.shown(test.railMail()),
              then: () => {
                  check(shell.standaloneSidebar, "the sidebar stands alone after Calendar")
                  const option = test.findShown(shell, c => c.objectName === "workspaceMail")
                  check(option !== null && option.Accessible.checked, "the switch shows Mail chosen")
                  test.press(test.control(shell, "Collapse sidebar"))
              } },
            { what: "collapsing the sidebar shows the rail",
              until: () => !shell.sidebarExpanded && test.shown(test.railMail())
                  && !test.shown(test.sidebarSwitcher()),
              then: () => {
                  const expand = test.findShown(main.contentItem, c => c.clicked !== undefined && c.text === "Expand sidebar")
                  check(expand !== null, "the rail's Expand sidebar button")
                  test.press(expand)
              } },
            { what: "opening it hides the rail again",
              until: () => shell.sidebarExpanded && test.shown(test.sidebarSwitcher())
                  && !test.shown(test.railMail()),
              then: () => {
                  shell.listPane.listView.forceActiveFocus(Qt.TabFocusReason)
                  main.requestActivate()
              } },
            // F6 (sidebar.md "Keys"): the sidebar's current mailbox → list → reader and round.
            { what: "the window is active for the keys",
              until: () => main.active && shell.inside(main.activeFocusItem, shell.listPane),
              then: () => test.key(Qt.Key_F6) },
            { what: "F6 from the list reaches the reader",
              until: () => shell.inside(main.activeFocusItem, shell.readerPane),
              then: () => test.key(Qt.Key_F6) },
            { what: "F6 from the reader reaches the sidebar's current mailbox",
              until: () => shell.inside(main.activeFocusItem, test.sidebarOf()) && main.activeFocusItem.current === true,
              then: () => {
                  check(main.activeFocusItem.text === "Unified Inbox", "the current mailbox has the focus, got " + main.activeFocusItem.text)
                  test.key(Qt.Key_F6)
              } },
            { what: "F6 from the sidebar reaches the list",
              until: () => shell.inside(main.activeFocusItem, shell.listPane),
              then: () => test.key(Qt.Key_F6, Qt.ShiftModifier) },
            { what: "Shift F6 goes back to the sidebar",
              until: () => shell.inside(main.activeFocusItem, test.sidebarOf()) && main.activeFocusItem.current === true }
        ]
    }
}
