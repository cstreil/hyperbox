import QtQuick
import QtQuick.Layouts
import Hyperbox.Ui

// The 48 px band at the top of a standalone sidebar (mail and calendar). On macOS the window
// buttons sit at its left; the empty band drags the window (WindowChrome), and the main action
// (Compose, New event) sits at the right at the place of Compose.
//     SidebarBand { actionObjectName: "sidebarCompose"; actionIcon: "pencil"; actionText: qsTr("Compose") }
Item {
    id: band
    objectName: "sidebarBand"

    // The room the macOS window buttons keep at the top; the band keeps clear of them.
    property real buttonsRoom: 0
    // Islands: the band ends `islandGap` before the panel's right edge.
    property int islandGap: 0
    property string actionObjectName: ""
    property string actionIcon: "pencil"
    property string actionText
    property string actionKbd
    // The tooltip's words: the action, or why it is off. Empty: `actionText`.
    property string actionTooltip: ""
    property bool actionEnabled: true
    property bool actionStrong: true
    signal actionClicked()

    function focusAction(reason = Qt.TabFocusReason) {
        action.forceActiveFocus(reason)
    }

    Layout.fillWidth: true
    Layout.leftMargin: 10
    Layout.rightMargin: 10 + islandGap
    // 48 px; the window buttons' safe area lies within it.
    Layout.preferredHeight: Math.max(48, buttonsRoom)

    SidebarIconButton {
        id: action
        objectName: band.actionObjectName
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        icon.name: band.actionIcon
        text: band.actionText
        tooltip: band.actionTooltip
        kbd: band.actionKbd
        strong: band.actionStrong
        enabled: band.actionEnabled
        onClicked: band.actionClicked()
    }
}
