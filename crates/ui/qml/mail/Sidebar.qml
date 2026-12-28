import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Hyperbox.Ui

// The mail panel beside the app rail (artboards on the
// Sidebar page): a header that names the account choice, Compose, then the mailboxes and folders
// of that choice. All accounts: the Unified Inbox, Starred, Sent, Drafts, the Outbox while it has
// mail, Scheduled while mail waits for its time (Send later), and each account's folders in a
// group. One account: its mailboxes, then its folders.
//
// Standalone, the panel is the only navigation column (the app rail is hidden in a wide mail
// window while the panel is open): a 48 px band holds Compose, the account switcher replaces the
// header, the Calendar row sits after the mailboxes, the folders have no heading or icons, and the
// foot holds Settings, More and the collapse button.
//     Sidebar {
//         accounts: [{ id: 1, name: "Gmail", tone: 1, address: "you@example.com", new: 2, open: true,
//                      rows: [{ key: "inbox", folder: "", label: "Inbox", icon: "inbox", depth: 0, count: 2 }, …] }]
//         selectedAccount: -1; selectedKey: "inbox"
//         onMailboxActivated: (account, key, folder) => …
//     }
// One number per account (notifications.md "Where the count shows"): the new mail, on its Inbox.
// Drafts and folders show no number: a folder with unread mail shows its name in weight 600. With
// `countUnread` the Inbox and each folder show their unread threads.
T.Pane {
    id: root

    // [{ id, name, tone, address, new, unread, rows, open, health, healthText }]; `rows` as `Mailboxes.json`.
    property var accounts: []
    // The selected mailbox: the account (-1 for all accounts), the key (`inbox`, `starred`, `sent`,
    // `drafts`, `outbox`, `scheduled`, `archive`, `spam`, `trash`), or a folder name. The account is also the
    // account choice that the rail shows.
    property real selectedAccount: -1
    property string selectedKey: "inbox"
    property string selectedFolder: ""
    // The numbers count unread threads, not new mail (Settings › Appearance › Sidebar counts).
    property bool countUnread: false
    // The Unified Inbox's number (the total of the accounts'), and the Outbox ({ count, failed,
    // scheduled }: `scheduled` counts the mail that waits for its time).
    property int unified: 0
    property var outbox: ({ count: 0, failed: false, scheduled: 0 })
    // One account only (S8): its mailboxes are the panel, and "Unified Inbox" never shows.
    readonly property bool single: accounts.length === 1
    // The narrow window's first page (S10): the panel fills the space beside the rail.
    property bool fill: false
    property bool contextEnabled: true
    // The sidebar is the only navigation column (the app rail is hidden beside it).
    property bool standalone: false
    // Standalone: Settings is the current page, More has a note, and a dev build its badge.
    property bool settingsCurrent: false
    property string moreNote: ""
    property string profile: ""
    // The room the macOS window buttons keep at the top; the band keeps clear of them.
    property real buttonsRoom: 0
    // Islands: the panel is an island on the chrome, `islandGap` from the edges.
    readonly property bool island: Theme.islands
    readonly property int islandGap: island ? 6 : 0

    // The account the panel shows, or null for all accounts.
    readonly property var account: single ? accounts[0] : accounts.find(a => a.id === selectedAccount) ?? null
    // Kept for the shell's menu check: the folders are in the panel now, with no menu.
    readonly property bool folderMenuOpen: false

    signal composeClicked()
    signal mailboxActivated(real account, string key, string folder)
    signal accountToggled(int index, bool open)
    // Standalone only: the Calendar row, the account switcher, the foot's Settings and More, and
    // the collapse button.
    signal calendarRequested(int reason)
    signal accountRequested(int index)
    signal settingsRequested(int reason)
    signal moreRequested(Item button)
    signal toggleRequested(int reason)
    // The folders whose sub-folders are hidden, by `folderKey`; the shell keeps them.
    property var closedFolders: ({})
    signal folderToggled(string key, bool open)

    // Threads dragged from the list (RowDrag): whether the mailbox or folder takes them, and their
    // drop on one that does. Its row lights up; a closed folder or account under the pointer opens.
    property var dropAllowed: (account, key, folder) => false
    signal threadsDropped(real account, string key, string folder)
    function takesDrop(place) { return !!place && dropAllowed(place.account, place.key, place.folder) }

    function folderKey(account, folder) { return account + ":" + folder.toLowerCase() }
    // The keys of the folders above this one, the nearest first.
    function keysAbove(account, folder) {
        const keys = []
        for (let at = folder.lastIndexOf("/"); at > 0; at = folder.lastIndexOf("/", at - 1))
            keys.push(folderKey(account, folder.slice(0, at)))
        return keys
    }
    function unreadUnder(rows, folder) {
        const above = folder.toLowerCase() + "/"
        return rows.some(row => row.count > 0 && row.folder.toLowerCase().startsWith(above))
    }

    // The mailbox list's one Tab stop takes the focus (F6), else Compose.
    function focusCurrent(reason = Qt.TabFocusReason) {
        const stop = entries(scroll.contentItem).find(item => item.tabStop)
        if (stop) stop.forceActiveFocus(reason)
        else (root.standalone ? bandCompose : compose).forceActiveFocus(reason)
    }
    function focusDestination(reason = Qt.TabFocusReason) { focusCurrent(reason) }
    function focusToggle(reason = Qt.TabFocusReason) {
        if (root.standalone) toggleButton.forceActiveFocus(reason)
    }
    function focusSettings(reason = Qt.TabFocusReason) {
        if (root.standalone) footSettings.forceActiveFocus(reason)
    }

    implicitWidth: Theme.sidebarWidth
    Layout.preferredWidth: fill ? -1 : Theme.sidebarWidth
    Layout.fillWidth: fill
    Layout.fillHeight: true
    padding: 0
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Mailboxes")

    background: Item {
        Rectangle {
            anchors { fill: parent; topMargin: root.islandGap; bottomMargin: root.islandGap; rightMargin: root.islandGap }
            radius: root.island ? Theme.radiusMd : 0
            color: root.island ? Theme.island : Theme.navGround
        }
        // No line between the standalone sidebar and the sheet.
        Separator {
            visible: !root.island && !root.fill && !root.standalone
            vertical: true
            anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
        }
    }

    // An Inbox's number. A problem hides the new mail, which then waits for a sync; the unread
    // threads here stay true.
    function inboxCount(account) {
        return countUnread ? account.unread ?? 0 : account.health ? 0 : account.new ?? 0
    }

    function isSelected(account, key, folder) {
        return selectedAccount === account && selectedFolder === folder && (folder !== "" || selectedKey === key)
    }

    // The visible rows under `item`, top to bottom.
    function entries(item) {
        const items = []
        const collect = item => {
            for (const child of item.children) {
                if (!child.visible) continue
                if (child instanceof SidebarItem) items.push(child)
                else collect(child)
            }
        }
        collect(item)
        return items
    }
    // The folder groups under `item`, for the drop area's spring opening.
    function groupsUnder(item) {
        const items = []
        const collect = item => {
            for (const child of item.children) {
                if (!child.visible) continue
                if (child.head !== undefined && child.toggled !== undefined && child.text !== undefined) items.push(child)
                else collect(child)
            }
        }
        collect(item)
        return items
    }
    // The first account with a problem, and its words; the closed switcher shows its icon.
    readonly property var problemAccount: accounts.find(a => (a.health ?? "") !== "") ?? null
    // Every problem with its account's name: another account than the chosen one may have it.
    readonly property string problemText: accounts.filter(a => (a.health ?? "") !== "")
        .map(a => a.name + " · " + (a.healthText ?? "")).join(", ")
    function accountCount(account) { return (countUnread ? account.unread : account.new) ?? 0 }
    function accountCountText(account) {
        const n = accountCount(account)
        if (n <= 0) return ""
        return countUnread ? qsTr("%1 unread").arg(Format.exactCount(n)) : qsTr("%1 new").arg(Format.exactCount(n))
    }
    function openAccountMenu() {
        if (root.single || root.accounts.length === 0) return
        if (switcher.visualFocus) accountMenu.popupFromKeyboard(switcher)
        else accountMenu.popup(switcher, 0, switcher.height + Theme.space1)
    }

    // Up and Down move the focus between the rows; Home and End go to the first and last.
    function moveFocus(from, step) {
        const items = entries(scroll.contentItem)
        const i = items.indexOf(from)
        const next = step === -Infinity ? 0 : step === Infinity ? items.length - 1 : i + step
        if (next >= 0 && next < items.length) items[next].forceActiveFocus(Qt.TabFocusReason)
    }

    // The mailbox list is one Tab stop (roving): the current row. The arrows move inside it.
    component Entry: SidebarItem {
        id: entry
        property bool tabStop: current
        // The mailbox or folder of the row, { account, key, folder }, for a drop.
        property var place: null
        dropTarget: dropSpot.over === entry && root.takesDrop(place)
        Layout.fillWidth: true
        onIsland: root.island
        focusPolicy: tabStop || activeFocus ? Qt.TabFocus : Qt.NoFocus
        Keys.onUpPressed: root.moveFocus(this, -1)
        Keys.onDownPressed: root.moveFocus(this, 1)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Home) root.moveFocus(this, -Infinity)
            else if (event.key === Qt.Key_End) root.moveFocus(this, Infinity)
            else return
            event.accepted = true
        }
    }

    // .hb-sidebar__label: padding 14px 10px 4px, 500 12px/16px, fg-subtle.
    component SectionLabel: Label {
        Layout.leftMargin: 10
        Layout.topMargin: 14
        Layout.bottomMargin: 4
        style: Theme.text.labelSm
        color: Theme.fgSubtle
    }

    // One account's mailboxes, then its folders (S3, S4); the standalone panel places its rows
    // around the Calendar entry instead (see the column below).
    component AccountRows: ColumnLayout {
        id: group
        required property var accountData
        readonly property var rows: root.standalone ? [] : (accountData?.rows ?? [])
        readonly property var folders: rows.filter(row => row.folder !== "")
        Layout.fillWidth: true
        spacing: 1

        Repeater {
            model: group.rows.filter(row => row.folder === "")
            delegate: Entry {
                required property var modelData
                icon.name: modelData.icon
                text: modelData.label
                count: modelData.key === "inbox" ? root.inboxCount(group.accountData) : 0
                countUnread: root.countUnread
                place: ({ account: group.accountData.id, key: modelData.key, folder: "" })
                current: root.isSelected(group.accountData.id, modelData.key, "")
                onClicked: root.mailboxActivated(group.accountData.id, modelData.key, "")
            }
        }
        SectionLabel {
            visible: !root.standalone && group.folders.length > 0
            text: qsTr("Folders")
        }
        FolderRows { accountData: root.standalone ? null : group.accountData }
    }

    // An account's folders, nested by path depth (Gmail categories first, as the store lists them).
    // A `parent` row opens and closes its sub-folders; a `group` row holds no mail and does only that.
    component FolderRows: ColumnLayout {
        id: folderRows
        required property var accountData
        // In a group: 12 px in from the head (22 px), a sub-folder 24 px more.
        property bool grouped: false
        // Standalone: no folder icons; the name lines up under the account's name (33 px from
        // the row's left, the slot and gap of the rows above), each level 16 px further in.
        property bool standalone: false
        Layout.fillWidth: true
        spacing: 1
        readonly property var rows: (accountData?.rows ?? []).filter(row => row.folder !== "")
        // A deeper level keeps this indent, so its name keeps some width.
        readonly property int deepest: 5
        Repeater {
            model: folderRows.rows
            delegate: Entry {
                required property var modelData
                icon.name: folderRows.standalone ? "" : modelData.icon
                iconShown: !folderRows.standalone
                standalone: folderRows.standalone
                text: modelData.label
                readonly property string key: root.folderKey(folderRows.accountData.id, modelData.folder)
                visible: !root.keysAbove(folderRows.accountData.id, modelData.folder).some(above => root.closedFolders[above])
                depth: Math.min(modelData.depth ?? 0, folderRows.deepest)
                leftPadding: folderRows.standalone ? 33 + 16 * depth
                    : folderRows.grouped ? 22 + 24 * Math.min(depth, 2) + 14 * Math.max(0, depth - 2)
                    : 10 + 20 * Math.min(depth, 2) + 14 * Math.max(0, depth - 2)
                expandable: modelData.parent ?? false
                expanded: !root.closedFolders[key]
                // Closed over the folder on screen: this row stands for it, also as the Tab stop.
                scope: expandable && !expanded && root.selectedAccount === folderRows.accountData.id
                    && root.keysAbove(root.selectedAccount, root.selectedFolder).includes(key)
                tabStop: current || scope
                onExpandToggled: root.folderToggled(key, !expanded)
                Keys.onLeftPressed: if (expandable && expanded) expandToggled()
                Keys.onRightPressed: if (expandable && !expanded) expandToggled()
                // A closed folder tells of the unread mail under it.
                unread: modelData.count > 0 || (expandable && !expanded && root.unreadUnder(folderRows.rows, modelData.folder))
                // A folder that is not counted has -1.
                count: root.countUnread ? Math.max(0, modelData.count) : 0
                countUnread: root.countUnread
                place: ({ account: folderRows.accountData.id, key: "", folder: modelData.folder })
                current: root.isSelected(folderRows.accountData.id, "", modelData.folder)
                onClicked: {
                    if (modelData.group) expandToggled()
                    else root.mailboxActivated(folderRows.accountData.id, "", modelData.folder)
                }
            }
        }
    }

    // A 30 x 30 icon button on the standalone panel (the mockup's .tool): Compose in the top
    // band, More and the collapse button in the foot. Its name and keys show in a tooltip.
    component IconTool: T.Button {
        id: tool
        property string accessibleText
        property string kbd
        // A 6 px fg dot at the top right (More's update note).
        property bool dot: false
        // The icon in fg beyond hover and focus (Compose, the band's main action).
        property bool strong: false
        implicitWidth: 30
        implicitHeight: 30
        padding: 0
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        display: T.AbstractButton.IconOnly
        Accessible.role: Accessible.Button
        Accessible.name: accessibleText !== "" ? accessibleText : text
        Accessible.description: KeyLabel.text(kbd)
        contentItem: Item {
            Icon {
                anchors.centerIn: parent
                name: tool.icon.name
                size: 16
                stroke: 1.5
                color: tool.down ? Theme.fg : tool.strong || tool.hovered || tool.visualFocus ? Theme.fg : Theme.fgMuted
            }
        }
        background: Rectangle {
            radius: Theme.radiusMd
            color: tool.down ? Theme.navPressed : tool.hovered ? Theme.navHover : "transparent"
            StateFade on color { instant: () => tool.hovered || tool.down }
            FocusRing { visible: tool.visualFocus; radius: Theme.radiusMd }
        }
        Rectangle {
            visible: tool.dot
            anchors { top: parent.top; right: parent.right; topMargin: 6; rightMargin: 6 }
            width: 6
            height: 6
            radius: 3
            color: Theme.fg
        }
        Tooltip {
            x: tool.width + Theme.space2
            y: Math.round((tool.height - height) / 2)
            visible: tool.hovered || tool.visualFocus
            text: tool.text
            kbd: tool.kbd
        }
    }

    // The account name's flight to the list (AppShell): how much of the header keeps its space,
    // 0 to 1, and the title hidden while its copy flies. Its parts, for the flight's places.
    property real headerReveal: 1
    property bool titleHidden: false
    readonly property Item titleMark: root.standalone ? whoMark : panelMark
    readonly property Item titleLabel: root.standalone ? whoTitle : panelTitle

    contentItem: ColumnLayout {
        opacity: root.island ? 1 : Theme.navOpacity
        spacing: 0

        // The header names the account choice: "All accounts" and the accounts, or the account and
        // its address (its problem in place of the address). Standalone, the account switcher
        // below takes its place.
        ColumnLayout {
            visible: !root.standalone
            Layout.fillWidth: true
            Layout.leftMargin: 18
            Layout.rightMargin: 18 + root.islandGap
            Layout.topMargin: (14 + root.islandGap) * root.headerReveal
            Layout.preferredHeight: implicitHeight * root.headerReveal
            clip: root.headerReveal < 1
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                opacity: root.titleHidden ? 0 : 1
                spacing: 8
                AccountMark {
                    id: panelMark
                    visible: root.account !== null && !root.single
                    tone: root.account?.tone ?? 1
                    glyph: (root.account?.letter ?? "") !== ""
                    iconPath: root.account?.iconPath ?? ""
                    letter: root.account?.letter ?? ""
                    avatar: root.account?.avatar ?? ""
                }
                Label {
                    id: panelTitle
                    objectName: "panelTitle"
                    Layout.fillWidth: true
                    style: Theme.text.subtitle
                    elide: Text.ElideRight
                    text: root.account ? root.account.name : qsTr("All accounts")
                }
            }
            Label {
                Layout.fillWidth: true
                opacity: root.headerReveal
                style: Theme.text.caption
                color: root.account?.health ? Theme.danger : Theme.fgSubtle
                elide: Text.ElideRight
                text: root.account ? (root.account.health ? root.account.healthText : root.account.address ?? "")
                    : root.accounts.map(a => a.name).join(", ")
            }
        }

        Button {
            id: compose
            visible: !root.standalone
            Layout.fillWidth: !root.fill
            Layout.preferredWidth: root.fill ? Math.min(320, root.availableWidth - 16 - root.islandGap) : -1
            Layout.leftMargin: 8
            Layout.rightMargin: 8 + root.islandGap
            Layout.topMargin: 10
            // 4 px here and 4 px inside the scroll: the first row's focus ring (4 px outside the
            // row) must not touch the scroll's clip.
            Layout.bottomMargin: 4
            enabled: root.contextEnabled
            variant: "primary"
            leading: true
            icon.name: "pencil"
            text: qsTr("Compose")
            kbd: Keymap.hint("mail.compose")
            onClicked: root.composeClicked()
        }

        // Standalone: the 48 px band. On macOS the window buttons sit at its left; the empty band
        // drags the window (WindowChrome), and Compose sits at the right.
        Item {
            id: topBand
            visible: root.standalone
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10 + root.islandGap
            // 48 px; the window buttons' safe area lies within it.
            Layout.preferredHeight: Math.max(48, root.buttonsRoom)
            IconTool {
                id: bandCompose
                objectName: "sidebarCompose"
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                icon.name: "pencil"
                text: qsTr("Compose")
                kbd: Keymap.hint("mail.compose")
                strong: true
                onClicked: root.composeClicked()
            }
        }

        // Standalone: the account switcher (the mockup's 36 px .who row). Up to three overlapping
        // account dots for All accounts, else the account's mark; its name and a chevron. With one
        // account the row names it and opens no menu.
        Item {
            id: switcherBox
            visible: root.standalone
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10 + root.islandGap
            Layout.preferredHeight: Math.round(36 * root.headerReveal)
            Layout.bottomMargin: 6 * root.headerReveal
            clip: root.headerReveal < 1
            opacity: root.titleHidden ? 0 : 1

            T.AbstractButton {
                id: switcher
                objectName: "accountSwitcher"
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 36
                enabled: root.contextEnabled
                hoverEnabled: true
                focusPolicy: root.single ? Qt.NoFocus : Qt.TabFocus
                leftPadding: 8
                rightPadding: 8
                spacing: 10
                Accessible.role: root.single ? Accessible.StaticText : Accessible.Button
                Accessible.checkable: !root.single
                Accessible.checked: accountMenu.opened
                Accessible.name: (root.account ? root.account.name : qsTr("All accounts"))
                    + (root.problemText !== "" ? ", " + root.problemText : "")
                onClicked: root.openAccountMenu()

                contentItem: RowLayout {
                    spacing: switcher.spacing
                    // The 15 px lead column of every row; the swatch or dots are centered in it.
                    Item {
                        id: whoMark
                        implicitWidth: 15
                        implicitHeight: 15
                        // All accounts: up to three overlapping dots in their account colors.
                        // Each dot's 5 px box overlaps its neighbour visually through the 11 px
                        // ring and 8 px dot centered in it; the boxes themselves do not overlap.
                        Row {
                            visible: root.account === null
                            anchors.centerIn: parent
                            Repeater {
                                model: root.account === null ? root.accounts.slice(0, 3) : []
                                delegate: Item {
                                    required property var modelData
                                    width: 5
                                    height: 8
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 11
                                        height: 11
                                        radius: 5.5
                                        color: root.island ? Theme.island : Theme.navGround
                                    }
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 8
                                        height: 8
                                        radius: 4
                                        color: Theme.accountColor(modelData.tone ?? 1)
                                    }
                                }
                            }
                        }
                        AccountMark {
                            visible: root.account !== null
                            anchors.centerIn: parent
                            tone: root.account?.tone ?? 1
                            glyph: root.account !== null
                            iconPath: root.account?.iconPath ?? ""
                            letter: root.account?.letter ?? ""
                            avatar: root.account?.avatar ?? ""
                        }
                    }
                    Label {
                        id: whoTitle
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        style: Theme.text.control
                        font.weight: 500
                        color: Theme.fg
                        elide: Text.ElideRight
                        text: root.account ? root.account.name : qsTr("All accounts")
                    }
                    // Any account's problem shows on the closed switcher; the rail's health icons
                    // are not beside it while the sidebar stands alone.
                    Icon {
                        visible: root.problemAccount !== null
                        name: root.problemAccount?.health === "offline" ? "wifi-off"
                            : root.problemAccount?.health === "cert" ? "shield-off"
                            : root.problemAccount?.health === "syncing" ? "refresh" : "alert"
                        size: 14
                        color: root.problemAccount?.health === "offline" ? Theme.warning
                            : root.problemAccount?.health === "signIn" || root.problemAccount?.health === "cert"
                                ? Theme.danger : Theme.fgMuted
                    }
                    Icon {
                        visible: !root.single && root.accounts.length > 0
                        name: "chevron-down"
                        size: 13
                        color: Theme.fgSubtle
                    }
                }
                background: Rectangle {
                    radius: Theme.radiusMd
                    color: switcher.down ? Theme.navPressed
                        : !root.single && switcher.hovered ? Theme.navHover : "transparent"
                    StateFade on color { instant: () => switcher.hovered || switcher.down }
                    FocusRing { visible: switcher.visualFocus; radius: Theme.radiusMd }
                }
                Tooltip {
                    x: switcher.width + Theme.space2
                    y: Math.round((switcher.height - height) / 2)
                    visible: (switcher.hovered || switcher.visualFocus) && root.problemText !== ""
                    text: root.problemText
                }
            }
        }

        // The account menu: All accounts, then each account with its mark, its new or unread
        // count (or its problem) and its key.
        Menu {
            id: accountMenu
            objectName: "accountSwitcherMenu"
            cardWidth: 252
            onClosed: if (root.standalone && switcher.visible) switcher.forceActiveFocus(Qt.PopupFocusReason)
            MenuItem {
                objectName: "allAccountsItem"
                text: qsTr("All accounts")
                icon.name: "layers"
                active: root.selectedAccount < 0
                onTriggered: {
                    accountMenu.close()
                    root.accountRequested(-1)
                }
            }
            MenuSeparator {}
            Repeater {
                model: root.accounts
                delegate: MenuItem {
                    required property var modelData
                    required property int index
                    text: modelData.name
                    account: modelData.tone ?? 0
                    active: root.selectedAccount === modelData.id
                    meta: (modelData.health ?? "") !== "" ? (modelData.healthText ?? "") : root.accountCountText(modelData)
                    kbd: index < 9 ? Keymap.hint("workspace.account" + (index + 1)) : ""
                    onTriggered: {
                        accountMenu.close()
                        root.accountRequested(index)
                    }
                }
            }
        }

        // .hb-sidebar__scroll: padding 0 8px 8px, gap 1px, with a 24 px fade at its bottom edge.
        Flickable {
            id: scroll
            enabled: root.contextEnabled
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.bottomMargin: root.islandGap
            Layout.rightMargin: root.islandGap
            contentHeight: column.implicitHeight + 16
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: false

            WheelScroller { flickable: scroll }

            // Dragged threads over the panel. One area for all rows, which finds the row under the
            // pointer again when the rows move under it, so a drop never goes to a row that left.
            DropArea {
                id: dropSpot
                objectName: "sidebarDrop"
                parent: scroll
                anchors.fill: parent
                keys: ["hyperbox/threads"]
                property Item over: null
                // px: the band at each edge that scrolls, as in ListPane's `checkDrag`.
                readonly property real edge: 32
                readonly property real pull: !containsDrag ? 0 : drag.y < edge ? drag.y - edge
                    : drag.y > height - edge ? drag.y - (height - edge) : 0

                function locate() {
                    const under = item => {
                        const at = mapToItem(item, drag.x, drag.y)
                        return at.x >= 0 && at.x < item.width && at.y >= 0 && at.y < item.height
                    }
                    over = !containsDrag ? null
                        : root.entries(scroll.contentItem)
                            .concat(root.groupsUnder(scroll.contentItem).map(group => group.head))
                            .find(under) ?? null
                }
                function openOver() {
                    if (over instanceof SidebarItem) {
                        if (over.expandable && !over.expanded) over.expandToggled()
                        return
                    }
                    const group = root.groupsUnder(scroll.contentItem).find(group => group.head === over)
                    if (group && !group.open) group.toggled(true, false)
                }
                onOverChanged: {
                    spring.stop()
                    if (over) spring.start()
                }
                onContainsDragChanged: locate()
                onPositionChanged: locate()
                onDropped: drop => {
                    const place = over?.place ?? null
                    drop.accepted = root.takesDrop(place)
                    if (drop.accepted) root.threadsDropped(place.account, place.key, place.folder)
                }
                Timer {
                    id: spring
                    interval: 700
                    onTriggered: dropSpot.openOver()
                }
                Connections {
                    target: scroll
                    enabled: dropSpot.containsDrag
                    function onContentYChanged() { dropSpot.locate() }
                    function onContentHeightChanged() { Qt.callLater(dropSpot.locate) }
                }
                FrameAnimation {
                    running: dropSpot.pull !== 0
                    // Up to 800 px/s, 25 px/s for each px into the band.
                    onTriggered: scroll.contentY = Math.max(0, Math.min(Math.max(0, scroll.contentHeight - scroll.height),
                        scroll.contentY + dropSpot.pull * 25 * frameTime))
                }
            }

            Rectangle {
                id: fadeEdge
                parent: scroll
                visible: scroll.contentHeight > scroll.height && !scroll.atYEnd
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 24
                z: 1
                readonly property color ground: root.island ? Theme.island : Theme.navGround
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(fadeEdge.ground, 0) }
                    GradientStop { position: 1; color: fadeEdge.ground }
                }
            }

            ColumnLayout {
                id: column
                anchors {
                    top: parent.top; left: parent.left; right: parent.right
                    topMargin: 4
                    leftMargin: root.standalone ? 10 : 8
                    rightMargin: root.standalone ? 10 : 8
                }
                spacing: 1

                // All accounts: the Unified Inbox and the mailboxes that span accounts.
                Repeater {
                    model: root.account ? [] : [
                        { key: "inbox", label: qsTr("Unified Inbox"), icon: "inbox", count: root.unified },
                        { key: "starred", label: qsTr("Starred"), icon: "star", count: 0 },
                        { key: "sent", label: qsTr("Sent"), icon: "send", count: 0 },
                        { key: "drafts", label: qsTr("Drafts"), icon: "file", count: 0 }
                    ].concat(root.outbox.count > 0 ? [{ key: "outbox", label: qsTr("Outbox"), icon: "clock", count: root.outbox.count, danger: root.outbox.failed }] : [])
                     .concat(root.outbox.scheduled > 0 ? [{ key: "scheduled", label: qsTr("Scheduled"), icon: "calendar", count: root.outbox.scheduled }] : [])
                    delegate: Entry {
                        required property var modelData
                        standalone: root.standalone
                        icon.name: modelData.icon
                        text: modelData.label
                        count: modelData.count
                        countUnread: root.countUnread && modelData.key === "inbox"
                        countDanger: modelData.danger ?? false
                        place: ({ account: -1, key: modelData.key, folder: "" })
                        current: root.isSelected(-1, modelData.key, "")
                        onClicked: root.mailboxActivated(-1, modelData.key, "")
                    }
                }

                // One account (chosen in the rail, or the only one): its mailboxes and folders,
                // then the Outbox while it has mail.
                AccountRows {
                    visible: !root.standalone && root.account !== null
                    accountData: root.account
                }
                // Standalone, one account: its mailboxes come first; its folders follow the
                // Calendar entry, with no "Folders" heading.
                Repeater {
                    model: root.standalone && root.account !== null
                        ? root.account.rows.filter(row => row.folder === "") : []
                    delegate: Entry {
                        required property var modelData
                        standalone: true
                        icon.name: modelData.icon
                        text: modelData.label
                        count: modelData.key === "inbox" ? root.inboxCount(root.account) : 0
                        countUnread: root.countUnread
                        place: ({ account: root.account.id, key: modelData.key, folder: "" })
                        current: root.isSelected(root.account.id, modelData.key, "")
                        onClicked: root.mailboxActivated(root.account.id, modelData.key, "")
                    }
                }
                Entry {
                    visible: root.account !== null && root.outbox.count > 0
                    standalone: root.standalone
                    icon.name: "clock"
                    text: qsTr("Outbox")
                    count: root.outbox.count
                    countDanger: root.outbox.failed
                    current: root.selectedKey === "outbox"
                    onClicked: root.mailboxActivated(root.selectedAccount, "outbox", "")
                }
                Entry {
                    visible: root.account !== null && (root.outbox.scheduled ?? 0) > 0
                    standalone: root.standalone
                    icon.name: "calendar"
                    text: qsTr("Scheduled")
                    count: root.outbox.scheduled ?? 0
                    current: root.selectedKey === "scheduled"
                    onClicked: root.mailboxActivated(root.selectedAccount, "scheduled", "")
                }
                // Standalone: Calendar opens the calendar, after Drafts/Outbox/Scheduled.
                Entry {
                    visible: root.standalone
                    standalone: true
                    icon.name: "calendar"
                    text: qsTr("Calendar")
                    place: null
                    onClicked: root.calendarRequested(visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason)
                }

                // The folder tree; standalone it sits 18 px below the mailboxes and the Calendar row.
                ColumnLayout {
                    id: tree
                    readonly property bool shown: root.account ? root.standalone
                        : root.accounts.some(a => a.rows.some(row => row.folder !== ""))
                    visible: tree.shown
                    Layout.fillWidth: true
                    Layout.topMargin: root.standalone && tree.shown ? 17 : 0
                    spacing: 1
                    // All accounts: each account's folders in a group that opens and closes (S11).
                    SectionLabel {
                        visible: !root.standalone && !root.account
                        text: qsTr("Folders")
                    }
                    // A count, not the accounts: the shell builds `accounts` again on each toggle and
                    // each new mail, and a list model would make every group again, in its end state,
                    // with no motion.
                    Repeater {
                        id: groups
                    model: root.account ? 0 : root.accounts.length
                    delegate: SidebarGroup {
                        id: accountGroup
                        required property int index
                        readonly property var modelData: root.accounts[index] ?? { rows: [] }
                        readonly property var folders: modelData.rows.filter(row => row.folder !== "")
                        visible: folders.length > 0
                        previous: index > 0 ? groups.itemAt(index - 1) : null
                        flickable: scroll
                        onIsland: root.island
                        standalone: root.standalone
                        animate: root.visible
                        text: modelData.name
                        tone: modelData.tone
                        iconPath: modelData.iconPath ?? ""
                        letter: modelData.letter ?? ""
                        avatar: modelData.avatar ?? ""
                        open: modelData.open ?? false
                        // The Inbox is not under the head, so no mail counts twice.
                        // A folder that is not counted has -1.
                        count: folders.reduce((n, row) => n + Math.max(0, row.count), 0)
                        onToggled: (open, all) => {
                            if (!all) return root.accountToggled(index, open)
                            for (let i = 0; i < root.accounts.length; i++) root.accountToggled(i, open)
                        }
                            sourceComponent: FolderRows {
                                accountData: accountGroup.modelData
                                grouped: true
                                standalone: root.standalone
                            }
                        }
                    }
                    // Standalone, one account: its folders after the Calendar entry.
                    FolderRows {
                        visible: root.standalone && root.account !== null
                        accountData: root.standalone ? root.account : null
                        standalone: true
                    }
                }
            }
        }

        // Standalone foot: Settings on the left, then the rail's More menu (with its note), the
        // dev badge and the collapse button.
        RowLayout {
            id: foot
            visible: root.standalone
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10 + root.islandGap
            Layout.topMargin: 4
            Layout.bottomMargin: 8
            spacing: 2
            SidebarItem {
                id: footSettings
                objectName: "workspaceSettings"
                standalone: true
                onIsland: root.island
                icon.name: "settings"
                text: qsTr("Settings")
                tip: qsTr("Settings")
                tipKbd: Keymap.hint("app.settings")
                current: root.settingsCurrent
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                onClicked: root.settingsRequested(visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason)
            }
            IconTool {
                id: moreButton
                objectName: "workspaceMore"
                icon.name: "more"
                text: root.moreNote !== "" ? qsTr("More · %1").arg(root.moreNote) : qsTr("More")
                accessibleText: root.moreNote !== "" ? qsTr("More, %1").arg(root.moreNote) : qsTr("More")
                dot: root.moreNote !== ""
                enabled: root.contextEnabled
                onClicked: root.moreRequested(this)
            }
            Badge {
                id: profileBadge
                objectName: "sideProfile"
                visible: root.profile !== ""
                Layout.alignment: Qt.AlignVCenter
                tone: "warning"
                text: qsTr("DEV")
                Accessible.name: qsTr("%1 profile").arg(root.profile)
                HoverHandler { id: profileHover }
                Tooltip {
                    x: -width - Theme.space2
                    y: Math.round((profileBadge.height - height) / 2)
                    visible: profileHover.hovered
                    text: qsTr("%1 profile: a debug build, with its own data").arg(root.profile)
                }
            }
            IconTool {
                id: toggleButton
                objectName: "workspaceToggle"
                icon.name: "sidebar"
                text: qsTr("Collapse sidebar")
                kbd: Keymap.hint("workspace.toggleSidebar")
                enabled: root.contextEnabled
                onClicked: root.toggleRequested(visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason)
            }
        }
    }
}
