import QtQuick
import QtQuick.Layouts
import Hyperbox.Ui

// One row of the Agenda list, drawn by a slot of the pool at a row of CalendarAgendaRows. The
// slot is fixed; scrolling hands it another row (modulo the pool size), so no item is made while
// the list scrolls.
Item {
    id: slot
    objectName: "calendarAgendaSlot"

    property var agenda: null
    property int slotIndex: -1
    property int rowIndex: -1
    property var row: null
    readonly property string kind: row ? row.kind : ""
    readonly property int day: row ? row.day : 0
    readonly property Item anchorItem: eventRow
    readonly property date dayDate: agenda && row ? agenda.dateOfDay(row.day) : new Date()
    readonly property var occurrence: row?.occurrence ?? null

    visible: row !== null
    width: agenda ? agenda.width : 0
    height: row ? row.rowHeight : 0

    // The rule above a new day section or a gap line.
    Rectangle {
        visible: slot.row?.separator === true
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 1
        color: Theme.line
    }

    // A run of days without events: one quiet line (.free).
    Label {
        visible: slot.kind === "gap"
        anchors {
            left: parent.left; right: parent.right; top: parent.top
            leftMargin: slot.agenda ? slot.agenda.listLeft + slot.agenda.headerWidth : 0
            rightMargin: slot.agenda ? slot.agenda.listRight : 0
            topMargin: (slot.row?.separator ? 1 : 0) + 9
        }
        text: slot.agenda && slot.row ? slot.agenda.gapText(slot.row.day, slot.row.endDay) : ""
        style: Theme.text.caption
        color: Theme.fgSubtle
        elide: Text.ElideRight
        maximumLineCount: 1
    }
    // The quiet end line at the ends of the synced window.
    Label {
        visible: slot.kind === "end"
        anchors {
            fill: parent
            topMargin: slot.row?.separator ? 1 : 0
        }
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: slot.row?.endKind === "start" ? qsTr("Nothing earlier is synced.")
            : qsTr("Nothing later is synced.")
        style: Theme.text.caption
        color: Theme.fgSubtle
        elide: Text.ElideRight
        maximumLineCount: 1
    }
    // A day row: the day header column and the event column.
    RowLayout {
        visible: slot.kind === "event" || slot.kind === "now" || slot.kind === "empty"
        anchors {
            fill: parent
            leftMargin: slot.agenda ? slot.agenda.listLeft : 0
            rightMargin: slot.agenda ? slot.agenda.listRight : 0
            topMargin: (slot.row?.separator ? 1 : 0)
                + (slot.row?.firstRow ? (slot.agenda?.sectionPad ?? 0) : 0)
            bottomMargin: slot.row?.lastRow ? (slot.agenda?.sectionPad ?? 0) : 0
        }
        spacing: 0

        Item {
            Layout.preferredWidth: slot.agenda ? slot.agenda.headerWidth : 0
            Layout.minimumWidth: slot.agenda ? slot.agenda.headerWidth : 0
            Layout.maximumWidth: slot.agenda ? slot.agenda.headerWidth : 0
            Layout.fillHeight: true
            CalendarAgendaDayHeader {
                visible: slot.row?.header === true
                    && !(slot.agenda && slot.agenda.stickyDay !== 0 && slot.agenda.stickyDay === slot.day)
                anchors {
                    left: parent.left; right: parent.right; top: parent.top
                    topMargin: slot.agenda ? slot.agenda.headerPadTop : 0
                }
                day: slot.dayDate
                today: slot.agenda ? slot.agenda.today : new Date()
            }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0

            Label {
                visible: slot.kind === "empty"
                anchors {
                    left: parent.left; right: parent.right; top: parent.top
                    topMargin: slot.agenda ? slot.agenda.headerPadTop : 0
                }
                text: qsTr("No events")
                style: Theme.text.body
                color: Theme.fgSubtle
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            // The now line among today's events (.now): the clock label and a rule.
            RowLayout {
                visible: slot.kind === "now"
                anchors {
                    left: parent.left; right: parent.right; top: parent.top
                    leftMargin: 12; rightMargin: 12
                }
                height: slot.agenda ? slot.agenda.nowHeight : 0
                spacing: 8
                Label {
                    Layout.alignment: Qt.AlignVCenter
                    text: slot.agenda?.nowText ?? ""
                    style: Theme.text.axis
                    font.weight: Font.DemiBold
                    color: Theme.accent
                    maximumLineCount: 1
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 2
                    Layout.alignment: Qt.AlignVCenter
                    radius: 1
                    color: Theme.accent
                }
            }

            CalendarAgendaRow {
                id: eventRow
                visible: slot.kind === "event"
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: slot.agenda ? slot.agenda.eventHeight : 0
                occurrence: slot.kind === "event" ? slot.occurrence : null
                colors: slot.occurrence && slot.agenda?.paletteData
                    ? slot.agenda.paletteData.eventColors(slot.occurrence.tone,
                        slot.occurrence.shade, slot.occurrence.calendarKey)
                    : ({})
                timeText: slot.occurrence && slot.agenda?.timeText
                    ? slot.agenda.timeText(slot.occurrence) : ""
                dayDate: slot.dayDate
                today: slot.agenda ? slot.agenda.today : new Date()
                clockMs: slot.agenda ? slot.agenda.clockMs : 0
                selected: slot.agenda ? slot.agenda.isSelected(slot.occurrence, slot.day) : false
                compact: slot.agenda ? slot.agenda.compact : false
                booked: slot.occurrence && slot.agenda?.bookedFor
                    ? !!slot.agenda.bookedFor(slot.occurrence) : false
                onChosen: at => slot.agenda?.chooseRow(slot.day, slot.occurrence, eventRow, at)
                onMenuAt: at => slot.agenda?.menuRequested(slot, slot.occurrence, at)
            }
        }
    }
}
