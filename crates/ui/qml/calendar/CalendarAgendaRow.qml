import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Hyperbox.Ui

// One event in the Agenda list (.e): calendar color bar, title, time, then the location, the
// day of a multi-day event or "<name> invites you"; an open invitation has a hollow bar and
// Reply; past events dim and declined or cancelled events use the other views' strikeout.
// `compact` is the narrow page (variant B): time in its own column and one line.
T.AbstractButton {
    id: row
    objectName: "agendaEventRow"

    property var occurrence: null
    property var colors: ({
        fill: Theme.cal1Fill, hover: Theme.cal1Hover, bar: Theme.cal1Bar,
        ink: Theme.cal1Ink, pastInk: Theme.cal1PastInk
    })
    property string timeText: ""
    property date dayDate: new Date()
    property date today: new Date()
    property double clockMs: 0
    property bool selected: false
    property bool compact: false
    property bool booked: false

    // `at` is relative to this row (the details card's anchor point).
    signal chosen(point at)
    signal menuAt(point at)

    // .e: grid column 3px bar, 1fr content, auto; .one .e: time 132px, 3px bar, 1fr, auto.
    readonly property int timeColumnWidth: 132
    readonly property int barWidth: 3
    readonly property int compactBarHeight: 18
    readonly property real barRadius: 1.5

    readonly property bool conflicted: !!occurrence?.conflict
    readonly property bool pending: occurrence?.pending === true
    readonly property bool cancelled: occurrence?.cancelled === true
    readonly property bool declined: occurrence?.response === "no" || cancelled
        || occurrence?.conflict?.kind === "deletedHere"
    readonly property bool openInvitation: (occurrence?.canRespond ?? false) && !cancelled
        && (!occurrence?.response || occurrence.response === "unanswered")
    readonly property bool past: {
        if (!occurrence) return false
        if (occurrence.allDay) {
            const a = Date.UTC(dayDate.getFullYear(), dayDate.getMonth(), dayDate.getDate())
            const t = Date.UTC(today.getFullYear(), today.getMonth(), today.getDate())
            return a < t
        }
        return occurrence.endMs <= clockMs
    }
    readonly property color ink: declined || past ? Theme.fgSubtle : Theme.fg
    readonly property color timeInk: compact
        ? (declined || past ? Theme.fgSubtle : Theme.fgMuted) : Theme.fgSubtle

    function parseDay(text) {
        const p = String(text ?? "").slice(0, 10).split("-").map(Number)
        return p.length === 3 && p.every(Number.isFinite) ? new Date(p[0], p[1] - 1, p[2], 12) : null
    }
    function dayDiff(a, b) {
        return Math.round((Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())
            - Date.UTC(b.getFullYear(), b.getMonth(), b.getDate())) / 86400000)
    }
    readonly property int spanDays: {
        if (!occurrence?.startDate || !occurrence?.endDate) return 1
        const a = parseDay(occurrence.startDate), b = parseDay(occurrence.endDate)
        if (!a || !b) return 1
        // An all-day end date is the day after the last; a timed end date is the last day.
        return Math.max(1, occurrence.allDay ? dayDiff(b, a) : dayDiff(b, a) + 1)
    }
    readonly property int dayOrdinal: {
        if (spanDays <= 1) return 1
        const a = parseDay(occurrence.startDate)
        return a ? Math.max(1, Math.min(spanDays, dayDiff(dayDate, a) + 1)) : 1
    }
    readonly property string inviter: {
        if (occurrence?.role !== "guest") return ""
        const organizer = (occurrence?.guests ?? []).find(g => g.status === "organizer"
            && !g.isSelf && !g.is_self)
        return organizer?.name ?? ""
    }
    readonly property string detailText: {
        if (!occurrence) return ""
        if (spanDays > 1) return qsTr("Day %1 of %2").arg(dayOrdinal).arg(spanDays)
        if ((occurrence.location ?? "") !== "") return occurrence.location
        if (inviter !== "" && occurrence.role === "guest") return qsTr("%1 invites you").arg(inviter)
        return ""
    }
    readonly property string responseLabel: {
        if (cancelled) return ", " + qsTr("Cancelled")
        switch (occurrence?.response) {
        case "no": return ", " + qsTr("Declined")
        case "maybe": return ", " + qsTr("Tentative")
        case "unanswered": return ", " + qsTr("Not answered")
        default: return ""
        }
    }
    readonly property string shownTime: timeText
    readonly property string shownDetail: detailText

    text: occurrence?.title ?? ""
    hoverEnabled: true
    // The list holds the focus; rows are its list items.
    focusPolicy: Qt.NoFocus
    leftPadding: 12
    rightPadding: 12
    topPadding: compact ? 8 : 7
    bottomPadding: compact ? 8 : 7
    implicitWidth: Math.round(Math.max(implicitBackgroundWidth + leftInset + rightInset,
        implicitContentWidth + leftPadding + rightPadding))
    implicitHeight: Math.round(Math.max(implicitBackgroundHeight + topInset + bottomInset,
        implicitContentHeight + topPadding + bottomPadding))
    Accessible.role: Accessible.ListItem
    Accessible.name: [shownTime, occurrence?.title ?? "", shownDetail].filter(t => t !== "").join(", ")
        + responseLabel
        + (conflicted ? ", " + qsTr("changed in two places") : pending ? ", " + qsTr("Waiting to sync") : "")
        + (booked ? ", " + qsTr("Booking") : "")
        + (openInvitation ? ", " + qsTr("Reply") : "")
    Accessible.selected: row.selected

    onClicked: row.chosen(Qt.point(pressX, pressY))
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: eventPoint => row.menuAt(eventPoint.position)
    }

    background: Rectangle {
        radius: Theme.radiusMd
        color: row.down ? Theme.surfacePressed : row.selected ? Theme.surfaceSelected
            : row.hovered ? Theme.surfaceHover : "transparent"
        border.width: row.declined ? 1 : 0
        border.color: Theme.lineStrong
    }

    contentItem: RowLayout {
        spacing: 12

        // Variant B: the time in its own 132 px column.
        Label {
            visible: row.compact
            Layout.preferredWidth: row.timeColumnWidth
            Layout.minimumWidth: row.timeColumnWidth
            Layout.maximumWidth: row.timeColumnWidth
            Layout.alignment: Qt.AlignVCenter
            text: row.shownTime
            style: Theme.text.row
            color: row.timeInk
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        // The calendar's color: a solid 3 px bar, hollow for an open invitation.
        Rectangle {
            Layout.preferredWidth: row.barWidth
            Layout.minimumWidth: row.barWidth
            Layout.maximumWidth: row.barWidth
            Layout.fillHeight: !row.compact
            Layout.preferredHeight: row.compact ? row.compactBarHeight : 1
            Layout.alignment: Qt.AlignVCenter
            radius: row.barRadius
            color: row.openInvitation ? "transparent" : (row.colors?.bar ?? "transparent")
            border.width: row.openInvitation ? 1 : 0
            border.color: row.colors?.bar ?? "transparent"
            opacity: row.declined ? 0.45 : row.past ? 0.5 : 1
        }

        // Variant A: two lines, the title and the time with its detail.
        ColumnLayout {
            visible: !row.compact
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            spacing: 0

            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: row.occurrence?.title ?? ""
                style: Theme.text.row
                font.weight: row.declined ? Font.Normal : Font.Medium
                font.strikeout: row.declined
                color: row.ink
                elide: Text.ElideRight
                maximumLineCount: 1
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 8
                Label {
                    Layout.alignment: Qt.AlignVCenter
                    text: row.shownTime
                    style: Theme.text.row
                    color: Theme.fgSubtle
                    maximumLineCount: 1
                }
                Label {
                    visible: row.shownDetail !== ""
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignVCenter
                    text: row.shownDetail
                    style: Theme.text.row
                    color: Theme.fgSubtle
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
                Item {
                    visible: row.shownDetail === ""
                    Layout.fillWidth: true
                }
            }
        }

        // Variant B: one line, title then the detail in the quiet color. The detail asks for no
        // width of its own, so it shortens before the title does.
        RowLayout {
            visible: row.compact
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            spacing: 10

            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.maximumWidth: Math.ceil(implicitWidth)
                Layout.alignment: Qt.AlignVCenter
                text: row.occurrence?.title ?? ""
                style: Theme.text.row
                font.weight: row.declined ? Font.Normal : Font.Medium
                font.strikeout: row.declined
                color: row.ink
                elide: Text.ElideRight
                maximumLineCount: 1
            }
            Label {
                visible: row.shownDetail !== ""
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 0
                Layout.alignment: Qt.AlignVCenter
                text: row.shownDetail
                style: Theme.text.row
                color: Theme.fgSubtle
                elide: Text.ElideRight
                maximumLineCount: 1
            }
            Item {
                visible: row.shownDetail === ""
                Layout.fillWidth: true
            }
        }

        // The conflict, waiting and booking marks, then Reply for an open invitation.
        RowLayout {
            Layout.alignment: Qt.AlignVCenter
            spacing: 6
            Icon {
                visible: row.conflicted || row.pending || row.booked
                name: row.conflicted ? "alert" : row.pending ? "cloud-upload" : "link"
                size: 12
                stroke: row.conflicted ? 2.25 : 1.75
                color: row.ink
                opacity: row.booked && !row.conflicted && !row.pending ? 0.8 : 1
            }
            Label {
                visible: row.openInvitation
                text: qsTr("Reply")
                style: Theme.text.labelSm
                color: Theme.accent
                maximumLineCount: 1
            }
        }
    }
}
