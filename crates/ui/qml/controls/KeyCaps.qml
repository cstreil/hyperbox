import QtQuick
import Hyperbox.Ui

// One key of one or more presses, as a row of keys shows it (Settings › Keyboard), VS Code's way:
// "+" between the caps of a press, a space between the presses.
//     KeyCaps { presses: ["G", "U"] }          // [G] [U]
//     KeyCaps { presses: ["Ctrl Shift L"] }    // [Ctrl]+[Shift]+[L], or [⇧⌘L] on macOS
// `presses` are the keymap's hints of each press (the table's `presses`).
Row {
    id: root

    property var presses: []
    // 20: in a row of keys; 18: in a sentence.
    property int size: 20
    property color keyColor: Theme.surface
    property color textColor: size === 20 ? Theme.fg : Theme.fgMuted
    property color edgeColor: Theme.lineStrong
    property bool flat: false

    // Wider than the "+" in a press (3 px), so two presses never read as one.
    spacing: 6
    Accessible.role: Accessible.StaticText
    function spoken(presses) {
        const parts = presses.map(p => KeyLabel.text(p))
        return parts.length < 2 ? (parts[0] ?? "") : parts.slice(1).reduce((a, b) => qsTr("%1 then %2").arg(a).arg(b), parts[0])
    }
    Accessible.name: spoken(root.presses)

    Repeater {
        model: root.presses
        delegate: Kbd {
            required property string modelData
            anchors.verticalCenter: parent.verticalCenter
            keys: modelData
            size: root.size
            joined: true
            keyColor: root.keyColor
            textColor: root.textColor
            edgeColor: root.edgeColor
            flat: root.flat
            Accessible.ignored: true
        }
    }
}
