import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Hyperbox.Ui

// The fold in a long thread (Hyperbox UI ThreadFold README): a run of read
// messages between the messages that always show. It is one quiet 40 px row on the page, like a
// collapsed message, with 1 px lines above and below.
//     ThreadFold { Layout.fillWidth: true; count: 21; senders: ["Omar Farouk", "Sara Nabil", "You"] }
// A click, Enter or Space shows the next step (10, or all when 12 or fewer are folded); Shift Enter
// or "Show all" shows every one. The reader moves the rows in; the fold only says what it holds.
Item {
    id: root

    // The folded messages.
    property int count: 0
    // The senders of the folded messages, by their first message in the fold ("You" for yours).
    property var senders: []
    // Their photos, in the same order; empty for initials.
    property var photos: []
    readonly property int step: 10
    // More than step + 2 folded: a step shows `step` and "Show all" shows the rest. Otherwise one
    // click shows all (a fold of 1 or 2 never stays).
    readonly property bool partial: count > step + 2
    readonly property int nextCount: partial ? step : count
    // The fold's place in the thread, for the signals.
    property int foldIndex: 0
    // Touch (LongThreadTouch): 48 px, the count and the actions only.
    property bool touch: false
    // Draws a state without input, for the gallery and the state matrix: hover | active | focus.
    property string forceState: ""
    // The same for "Show all": hover | active | focus.
    property string allState: ""
    // Shows the fold's tooltip with no pointer or focus (the hover board).
    property bool tooltipShown: false

    signal unfoldClicked(int foldIndex, int count)
    signal unfoldAllClicked(int foldIndex)

    // The fold row, for focus: it keeps focus while it holds messages.
    readonly property alias button: main
    readonly property alias showAllButton: showAll
    function unfold() { root.unfoldClicked(root.foldIndex, root.nextCount) }
    function unfoldAll() { root.unfoldAllClicked(root.foldIndex) }

    // What it says at its end (ReaderPane.places).
    function trails() { return [{ item: what, x: what.mapToItem(root, 0, 0).x, y: 0, height }] }

    function firstName(name) { return String(name).split(" ")[0] }
    // "Omar and Sara"; "Omar, Sara and Dana"; "Omar, Sara and 4 others".
    function names(list, short) {
        const n = list.map(s => short ? firstName(s) : s)
        if (n.length < 3) return n.join(qsTr(" and "))
        if (n.length === 3) return qsTr("%1, %2 and %3").arg(n[0]).arg(n[1]).arg(n[2])
        return qsTr("%1, %2 and %3\u00a0others").arg(n[0]).arg(n[1]).arg(n.length - 2)
    }
    readonly property string countText: count === 1 ? qsTr("1\u00a0older message") : qsTr("%1\u00a0older messages").arg(count)
    readonly property string actionText: partial ? qsTr("Show %1 more").arg(step) : qsTr("Show %1").arg(countText)

    implicitWidth: row.implicitWidth
    // .hb-fold: min-height 40px (touch 48px), as a collapsed message.
    implicitHeight: Math.max(touch ? 48 : 40, row.implicitHeight)

    // The 1 px lines above and below the row, as between collapsed messages. The bottom line sits
    // just past the row, so two rows that touch share one line.
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 1
        color: Theme.line
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.bottom }
        height: 1
        color: Theme.line
    }

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: 4

        T.AbstractButton {
            id: main
            objectName: "threadFold"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            focusPolicy: Qt.StrongFocus
            hoverEnabled: true
            readonly property bool showHover: hovered || root.forceState === "hover"
            readonly property bool showActive: down || root.forceState === "active"
            readonly property bool showFocus: visualFocus || root.forceState === "focus"
            readonly property color ink: showHover || showActive || showFocus ? Theme.fg : Theme.fgMuted
            readonly property color quietInk: showHover || showActive || showFocus ? Theme.fg : Theme.fgSubtle

            // The row starts and ends with the page column, as a collapsed message does.
            leftPadding: root.touch ? 12 : 0
            rightPadding: root.touch ? 12 : 0
            implicitWidth: implicitContentWidth + leftPadding + rightPadding
            implicitHeight: Math.max(root.touch ? 48 : 40, implicitContentHeight)

            Accessible.role: Accessible.Button
            Accessible.name: root.partial
                ? qsTr("Show %1 of %2, from %3").arg(root.step).arg(root.countText.replace("\u00a0", " ")).arg(root.names(root.senders, false))
                : qsTr("Show %1, from %2").arg(root.countText.replace("\u00a0", " ")).arg(root.names(root.senders, false))
            Accessible.description: root.partial ? KeyLabel.text("Enter") + ", " + KeyLabel.text("Shift Enter") : KeyLabel.text("Enter")

            onClicked: root.unfold()
            Keys.onPressed: event => {
                if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
                event.accepted = true
                if (event.modifiers & Qt.ShiftModifier) root.unfoldAll()
                else root.unfold()
            }

            background: Rectangle {
                radius: Theme.radiusMd
                color: "transparent"
                FocusRing {
                    visible: main.showFocus
                    radius: Theme.radiusMd
                }
            }

            contentItem: RowLayout {
                spacing: 8
                // .hb-fold__faces: up to 3 avatars, 20 px, 4 px overlap, the first on top; a 2 px
                // ring in the ground color cuts each one out of the face under it, and the letters
                // stay whole.
                Row {
                    visible: !root.touch && root.senders.length > 0
                    spacing: -4
                    Repeater {
                        model: root.senders.slice(0, 3)
                        Item {
                            required property int index
                            required property string modelData
                            z: 3 - index
                            width: 20
                            height: 20
                            Rectangle {
                                anchors { fill: parent; margins: -2 }
                                radius: width / 2
                                color: Theme.pageGround
                            }
                            Avatar {
                                anchors.fill: parent
                                size: 20
                                name: parent.modelData
                                photoSource: root.photos[parent.index] ?? ""
                            }
                        }
                    }
                }
                // The count is the row's sender column: fg-muted, 13/18, 500, tabular figures.
                Label {
                    style: root.countStyle
                    color: main.ink
                    font.features: { "tnum": 1 }
                    text: root.countText
                }
                // The names are its one line of text: fg-subtle 12/16; the names elide first.
                Label {
                    visible: !root.touch
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.maximumWidth: Math.ceil(implicitWidth)
                    style: Theme.text.caption
                    color: main.quietInk
                    elide: Text.ElideRight
                    text: root.names(root.senders, true)
                }
                Item { Layout.fillWidth: true }
                // The way in is at the end of the row, as the date is: "Show 10 more" and a 14 px
                // chevron, fg-subtle, fg on hover and focus.
                RowLayout {
                    id: what
                    spacing: 4
                    Label {
                        visible: root.partial
                        style: Theme.text.caption
                        color: main.quietInk
                        text: qsTr("Show %1\u00a0more").arg(root.step)
                    }
                    Icon {
                        name: "chevron-down"
                        size: 14
                        color: main.showHover || main.showFocus ? Theme.fg : Theme.fgSubtle
                    }
                }
            }

            // Above the row, at the faces (.hb-fold__tip): "Show 10 more  Enter". On keyboard focus
            // it shows at once.
            Tooltip {
                delay: main.visualFocus || root.tooltipShown || TooltipState.open > 0 ? 0 : Theme.timing.delayTooltip
                visible: root.tooltipShown || main.hovered || main.visualFocus
                text: root.actionText
                kbd: "Enter"
                // Over the card above's time at the end of the row, not over its words (.hb-fold__tip).
                x: main.width - width - 8
                y: -height - 4
            }
        }

        // .hb-fold__all: a ghost button, 28 px (touch: touch-target), padding 0 8px (touch 12px).
        Button {
            id: showAll
            objectName: "threadFoldShowAll"
            visible: root.partial
            variant: "ghost"
            size: "sm"
            implicitHeight: root.touch ? Theme.touchTarget : 28
            leftPadding: root.touch ? 12 : 8
            rightPadding: leftPadding
            forceState: root.allState
            text: qsTr("Show all")
            tooltip: qsTr("Show all %1").arg(root.count)
            kbd: "Shift Enter"
            onClicked: root.unfoldAll()
        }
    }

    // .hb-fold__count: 13/18, 500 (no token has this pair).
    readonly property QtObject countStyle: Theme.TextStyle {
        font: Qt.font({ family: Theme.fontSans, pixelSize: Theme.px(13), weight: 500 })
        lineHeight: Theme.px(18)
    }
}
