import QtQuick
import QtQuick.Layouts
import Hyperbox.Ui

// Drags a thread row of a list with the mouse, or all checked rows when the row is one of them, to a
// place that takes threads (Sidebar `dropAllowed`). A card with the subject, or how many threads,
// follows the pointer. Esc ends the drag with nothing done. The rows stay where they are: the owner
// moves the threads on a drop.
// Each row has a Grip. One handler over the whole list took the press before the rows, and no
// click reached them.
Item {
    id: root
    objectName: "rowDrag"

    // A drag can start.
    property bool allowed: true
    property int checkedCount: 0
    // The key of a drag of threads, for a DropArea's `keys`.
    readonly property string key: "hyperbox/threads"
    readonly property alias card: card
    property bool dragging: false
    // A drag of the row of `thread` starts; it ends after its drop, or with none.
    signal started(real thread)
    signal ended()

    property Item focusBefore: null
    // The pointer, in the window.
    property point pointer

    function begin(row) {
        if (dragging || row.model?.threadId === undefined) return
        label.text = row.checked && checkedCount > 1 ? qsTr("%1 threads").arg(checkedCount.toLocaleString(Format.locale, "f", 0))
            : row.subject || qsTr("(no subject)")
        dragging = true
        // Esc is the drag's while it runs, not the selection's.
        focusBefore = Window.activeFocusItem
        forceActiveFocus()
        started(row.model.threadId)
        card.Drag.active = true
    }
    function finish(drop) {
        if (!dragging) return
        if (drop) card.Drag.drop()
        else card.Drag.cancel()
        dragging = false
        if (activeFocus && focusBefore) focusBefore.forceActiveFocus()
        focusBefore = null
        ended()
    }
    Keys.onShortcutOverride: event => event.accepted = dragging && event.key === Qt.Key_Escape
    Keys.onEscapePressed: finish(false)

    component Grip: DragHandler {
        required property Item row
        required property RowDrag drag
        target: null
        enabled: drag.allowed
        acceptedButtons: Qt.LeftButton
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        acceptedModifiers: Qt.NoModifier
        onCanceled: drag.finish(false)
        // A list that hides, or turns to another page, ends the drag with no drop.
        onActiveChanged: active ? drag.begin(row) : drag.finish(enabled && drag.visible)
        onCentroidChanged: if (active) drag.pointer = centroid.scenePosition
    }

    // Over the whole window, beside the pointer.
    Surface {
        id: card
        readonly property point offset: Qt.point(14, 10)
        parent: root.Window.contentItem ?? root
        z: 1000
        visible: root.dragging
        x: root.pointer.x + offset.x
        y: root.pointer.y + offset.y
        width: content.implicitWidth + 20
        height: 32
        level: Theme.shadow.popover
        radius: Theme.radiusMd
        color: Theme.surfaceRaised
        Drag.dragType: Drag.Internal
        Drag.keys: [root.key]
        Drag.hotSpot: Qt.point(-offset.x, -offset.y)
        RowLayout {
            id: content
            anchors.centerIn: parent
            spacing: 8
            Icon { name: "mail"; size: 15; color: Theme.fgMuted }
            Label {
                id: label
                Layout.maximumWidth: 240
                style: Theme.text.label
                elide: Text.ElideRight
            }
        }
    }
}
