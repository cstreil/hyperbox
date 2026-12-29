import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Hyperbox.Ui

// Both mail and loading rows place their content in these same cells.
T.ItemDelegate {
    id: row
    property string density: "comfortable"
    readonly property bool comfortable: density === "comfortable"
    readonly property int rowHeight: comfortable ? Theme.rowComfortable : Theme.rowCompact
    property alias leadItems: leadCell.data
    property alias senderItems: senderCell.data
    property alias subjectItems: line.data
    // Meta (attachment, star, account mark) and time are separate cells: in Compact all sit at
    // the end of the line; in Comfortable the time is on the first line at the right, and the
    // meta on the second. `metaShown` lets an empty meta cell give its space to the time.
    property alias metaItems: metaCell.data
    property alias timeItems: timeCell.data
    property bool metaShown: true
    readonly property alias subjectCellWidth: line.width
    // The width of the start of the line that is never cut (a code, with the status before it), or
    // 0. In a narrow compact list the sender gives way to it, to two letters and an ellipsis.
    property int lineMinimum: 0
    readonly property int senderMinimum: lineMinimum > 0 ? 34 : senderWidth
    // Where the subject and the meta begin in the row, the gap before the meta with it.
    function textX() { return line.mapToItem(row, 0, 0).x }
    function metaX() { return tail.mapToItem(row, 0, 0).x - spacing }

    // .hb-thread: margin 0 8px; the 14 px lead column sits at the fill's edge, 2 px left of the
    // text (.mail: padding 0 12px inside the 8 px inset, .mail:before at its left edge).
    // .hb-thread: column-gap 12px in Comfortable, 8px in Compact.
    // A `wide` list gives the Compact sender 180 px (artboard LayoutFull).
    property bool wide: false
    readonly property int leadWidth: 14
    readonly property int leadGap: 2
    readonly property int senderWidth: wide ? 180 : 112
    readonly property int timeWidth: 38

    implicitWidth: Math.round(Math.max(implicitBackgroundWidth + leftInset + rightInset, implicitContentWidth + leftPadding + rightPadding))
    implicitHeight: Math.round(Math.max(rowHeight, implicitContentHeight + topPadding + bottomPadding))
    leftInset: 8
    rightInset: 8
    leftPadding: leftInset
    rightPadding: rightInset + 12
    topPadding: 0
    bottomPadding: 0
    spacing: comfortable ? 12 : 8
    contentItem: RowLayout {
        spacing: row.leadGap

        // Lead: the unread dot, or the checkbox in multi-select.
        Item {
            id: leadCell
            Layout.preferredWidth: row.leadWidth
            Layout.minimumWidth: row.leadWidth
            Layout.maximumWidth: row.leadWidth
            Layout.fillHeight: true
        }

        // Compact: sender, then subject and snippet, then the meta and the time (one line).
        // Comfortable: sender and time over subject, snippet and meta (two lines); the right
        // column holds the time above the meta, as wide as the wider of them.
        GridLayout {
            id: cells
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.minimumWidth: 0
            columns: row.comfortable ? 2 : 3
            columnSpacing: row.spacing
            rowSpacing: 1

            // The name (cut with an ellipsis) and the message count, 6 px apart.
            RowLayout {
                id: senderCell
                Layout.row: 0
                Layout.column: 0
                Layout.fillWidth: row.comfortable || row.lineMinimum > 0 // else it never shrinks
                Layout.preferredWidth: row.comfortable ? -1 : row.senderWidth
                Layout.minimumWidth: row.comfortable ? 0 : row.senderMinimum
                Layout.maximumWidth: row.comfortable ? Number.POSITIVE_INFINITY : row.senderWidth
                Layout.fillHeight: false
                // 6 px between name and count as a margin, so the trailing filler adds no spacing.
                spacing: 0
            }

            // Status, subject and snippet: one line whose overflow is hidden.
            RowLayout {
                id: line
                Layout.row: row.comfortable ? 1 : 0
                Layout.column: row.comfortable ? 0 : 1
                Layout.fillWidth: true
                Layout.fillHeight: false
                // A layout shrinks its items between these two in proportion, so with equal ones
                // only the sender shrinks.
                Layout.minimumWidth: row.lineMinimum
                Layout.preferredWidth: row.lineMinimum > 0 ? row.lineMinimum : -1
                // The pill is higher than the text: 1 px lower keeps it clear of the sender.
                Layout.topMargin: row.comfortable && row.lineMinimum > 0 ? 1 : 0
                Layout.bottomMargin: -Layout.topMargin
                spacing: 0
            }

            // Compact: meta then time at the end of the line. Comfortable: the time over the meta
            // in the right column, right-aligned, 1 px apart (.mail: row-gap 1px).
            GridLayout {
                id: tail
                Layout.row: 0
                Layout.column: row.comfortable ? 1 : 2
                Layout.rowSpan: row.comfortable ? 2 : 1
                Layout.fillHeight: row.comfortable
                columns: row.comfortable ? 1 : 2
                columnSpacing: 8
                rowSpacing: 1

                RowLayout {
                    id: metaCell
                    // Comfortable keeps the empty line, so the time stays beside the sender.
                    visible: row.metaShown || row.comfortable
                    Layout.row: row.comfortable ? 1 : 0
                    Layout.column: 0
                    Layout.preferredHeight: Theme.text.row.lineHeight
                    Layout.minimumHeight: Theme.text.row.lineHeight
                    Layout.maximumHeight: Theme.text.row.lineHeight
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    Layout.fillWidth: false
                    Layout.fillHeight: false
                    Layout.minimumWidth: implicitWidth
                    spacing: 8
                }

                RowLayout {
                    id: timeCell
                    Layout.row: 0
                    Layout.column: row.comfortable ? 0 : (row.metaShown ? 1 : 0)
                    Layout.preferredHeight: Theme.text.row.lineHeight
                    Layout.minimumHeight: Theme.text.row.lineHeight
                    Layout.maximumHeight: Theme.text.row.lineHeight
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    Layout.fillWidth: false
                    Layout.fillHeight: false
                    Layout.minimumWidth: implicitWidth
                    spacing: 8
                }
            }
        }
    }
}
