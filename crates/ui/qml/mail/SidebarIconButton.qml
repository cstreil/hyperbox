import QtQuick
import QtQuick.Templates as T
import Hyperbox.Ui

// A 30 x 30 icon button of the standalone sidebar: Compose and New event in the top band, More and
// the collapse button in the foot. Its name and keys show in a tooltip.
//     SidebarIconButton { icon.name: "pencil"; text: qsTr("Compose"); kbd: …; strong: true }
T.Button {
    id: tool

    // The screen-reader name when the tooltip names something else ("More, 1 update").
    property string accessibleText
    property string kbd
    // A 6 px fg dot at the top right (More's update note).
    property bool dot: false
    // The icon in fg beyond hover and focus (Compose, New event, the band's main action).
    property bool strong: false
    // What the tooltip says: the action, or why it is off. Empty: `text`.
    property string tooltip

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
    // A disabled button (New event with no calendar) still says why on hover: a disabled control
    // takes no hover events of its own, so its parent's pointer is used, as in IconButton.
    HoverHandler {
        id: parentHover
        parent: tool.parent
        enabled: !tool.enabled && tool.visible && (tool.tooltip !== "" || tool.text !== "")
    }
    readonly property bool pointerOver: hovered
        || (parentHover.hovered && tool.visible && tool.contains(tool.mapFromItem(tool.parent, parentHover.point.position)))
    Tooltip {
        x: tool.width + Theme.space2
        y: Math.round((tool.height - height) / 2)
        visible: tool.visible && (tool.pointerOver || tool.visualFocus)
        text: tool.tooltip !== "" ? tool.tooltip : tool.text
        kbd: tool.kbd
    }
}
