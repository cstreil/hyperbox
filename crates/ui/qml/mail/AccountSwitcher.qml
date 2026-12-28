import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Hyperbox.Ui

// The account switcher of a standalone sidebar (mail and calendar), and its menu: the 36 px row
// under the top band. Up to three overlapping account dots for All accounts, else the account's
// mark; its name and a chevron. With one account the row names it and opens no menu.
//     AccountSwitcher {
//         accounts: [{ id: 1, name: "Gmail", tone: 1, new: 2, health: "", healthText: "" }]
//         selectedAccount: -1
//         onAccountRequested: index => …
//     }
Item {
    id: root

    // [{ id, name, tone, new, unread, health, healthText, iconPath, letter, avatar }].
    property var accounts: []
    // The chosen account's id, or -1 for all accounts.
    property real selectedAccount: -1
    property bool countUnread: false
    property bool contextEnabled: true
    property bool island: false
    property int islandGap: 0
    // The scope flight (AppShell) shrinks the row while the account name flies to the list.
    property real headerReveal: 1
    property bool titleHidden: false

    signal accountRequested(int index)

    // The parts the shell's scope flight takes its places from.
    readonly property alias mark: whoMark
    readonly property alias label: whoTitle
    readonly property bool single: accounts.length === 1
    readonly property var account: single ? accounts[0] : accounts.find(a => a.id === selectedAccount) ?? null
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
    function openMenu() {
        if (root.single || root.accounts.length === 0) return
        if (switcher.visualFocus) accountMenu.popupFromKeyboard(switcher)
        else accountMenu.popup(switcher, 0, switcher.height + Theme.space1)
    }

    Layout.fillWidth: true
    Layout.leftMargin: 10
    Layout.rightMargin: 10 + islandGap
    Layout.preferredHeight: Math.round(36 * headerReveal)
    Layout.bottomMargin: 6 * headerReveal
    clip: headerReveal < 1
    opacity: titleHidden ? 0 : 1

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
        onClicked: root.openMenu()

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

    // The account menu: All accounts, then each account with its mark, its new or unread
    // count (or its problem) and its key.
    Menu {
        id: accountMenu
        objectName: "accountSwitcherMenu"
        cardWidth: 252
        onClosed: if (switcher.visible) switcher.forceActiveFocus(Qt.PopupFocusReason)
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
}
