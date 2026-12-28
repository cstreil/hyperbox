import QtQuick
import QtQuick.Layouts
import Hyperbox.Ui

// The foot of a standalone sidebar (mail and calendar): Settings on the left, then More (with its
// note), the dev badge and the collapse button.
//     SidebarFoot { settingsCurrent: …; moreNote: …; profile: …; onSettingsRequested: … }
RowLayout {
    id: foot
    objectName: "sidebarFoot"

    property bool settingsCurrent: false
    property bool contextEnabled: true
    property string moreNote: ""
    property string profile: ""
    property bool island: false
    property int islandGap: 0

    signal settingsRequested(int reason)
    signal moreRequested(Item button)
    signal toggleRequested(int reason)

    function focusSettings(reason = Qt.TabFocusReason) {
        footSettings.forceActiveFocus(reason)
    }
    function focusToggle(reason = Qt.TabFocusReason) {
        toggleButton.forceActiveFocus(reason)
    }

    Layout.fillWidth: true
    Layout.leftMargin: 10
    Layout.rightMargin: 10 + islandGap
    Layout.topMargin: 4
    Layout.bottomMargin: 8
    spacing: 2

    SidebarItem {
        id: footSettings
        objectName: "workspaceSettings"
        standalone: true
        onIsland: foot.island
        icon.name: "settings"
        text: qsTr("Settings")
        tip: qsTr("Settings")
        tipKbd: Keymap.hint("app.settings")
        current: foot.settingsCurrent
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        onClicked: foot.settingsRequested(visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason)
    }
    SidebarIconButton {
        id: moreButton
        objectName: "workspaceMore"
        icon.name: "more"
        text: foot.moreNote !== "" ? qsTr("More · %1").arg(foot.moreNote) : qsTr("More")
        accessibleText: foot.moreNote !== "" ? qsTr("More, %1").arg(foot.moreNote) : qsTr("More")
        dot: foot.moreNote !== ""
        enabled: foot.contextEnabled
        onClicked: foot.moreRequested(moreButton)
    }
    Badge {
        id: profileBadge
        objectName: "sideProfile"
        visible: foot.profile !== ""
        Layout.alignment: Qt.AlignVCenter
        tone: "warning"
        text: qsTr("DEV")
        Accessible.name: qsTr("%1 profile").arg(foot.profile)
        HoverHandler { id: profileHover }
        Tooltip {
            x: -width - Theme.space2
            y: Math.round((profileBadge.height - height) / 2)
            visible: profileHover.hovered
            text: qsTr("%1 profile: a debug build, with its own data").arg(foot.profile)
        }
    }
    SidebarIconButton {
        id: toggleButton
        objectName: "workspaceToggle"
        icon.name: "sidebar"
        text: qsTr("Collapse sidebar")
        kbd: Keymap.hint("workspace.toggleSidebar")
        enabled: foot.contextEnabled
        onClicked: foot.toggleRequested(visualFocus ? Qt.TabFocusReason : Qt.MouseFocusReason)
    }
}
