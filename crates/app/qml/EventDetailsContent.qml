import QtQuick
import QtQuick.Layouts
import Hyperbox
import Hyperbox.Ui

// The shared body of an open event: the card beside the calendar and the agenda's right pane.
// `pane` lays it out for the pane (the reader's title size, facts, guests always shown, notes
// under a line, and no answer row: the pane's own bar answers). The card keeps its popup layout
// and answer row.
ColumnLayout {
    id: root

    property var event: null
    // The calendar's color; without one, the account's.
    property color markColor: "transparent"
    property bool gravatar: false
    property string senderFaces: "initials"
    property bool pane: false
    // Animate disclosures while the card is open; the pane shows them at once.
    property bool animate: true
    property var booking: null
    property var openMeeting: url => Qt.openUrlExternally(url)
    property string choosing: ""
    property string refused: ""
    property bool askGuests: false
    property bool guestsExpanded: true
    property bool invitationExpanded: false
    property bool joinFailed: false
    property bool linkCopied: false

    readonly property var conflict: event?.conflict ?? null
    readonly property var guests: event?.guests ?? []
    readonly property bool cancelled: event?.cancelled === true
    readonly property string meeting: event?.joinUrl ?? ""
    readonly property bool hasMeeting: !cancelled && /^https:\/\/[^\s]+$/i.test(meeting)
    // The calendar and account as the card shows them; the pane's fact row reads with a comma.
    readonly property string accountLine: {
        const separator = pane ? ", " : " · "
        return [event?.calendar, event?.account].filter((name, i, names) => name && names.indexOf(name) === i).join(separator)
    }
    readonly property var responseChoices: [
        { label: qsTr("Yes"), response: "yes", verb: "accepted" },
        { label: qsTr("Maybe"), response: "maybe", verb: "tentative" },
        { label: qsTr("No"), response: "no", verb: "declined" }
    ]
    // .det h2: 22px/28px, 600, letter-spacing -0.015em, as the reader's subject.
    readonly property QtObject paneTitleStyle: Theme.TextStyle {
        font: Qt.font({ family: Theme.text.title.font.family, pixelSize: Theme.px(22), weight: 600,
                        letterSpacing: Theme.px(22) * -0.015 })
        lineHeight: Theme.px(28)
    }
    // .when: 15px/24px.
    readonly property QtObject paneWhenStyle: Theme.TextStyle {
        font: Qt.font({ family: Theme.text.body.font.family, pixelSize: Theme.px(15), weight: 400 })
        lineHeight: Theme.px(24)
    }
    // .note: line-height 23px.
    readonly property int noteLineHeight: Theme.px(23)

    signal actionRequested(string action)
    signal keepRequested()
    signal useProviderRequested()
    signal bookingDone(string text)
    signal closeRequested()
    signal resetRequested()

    function reset() {
        guestsExpanded = true
        invitationExpanded = false
        choosing = ""
        refused = ""
        askGuests = false
        joinFailed = false
        linkCopied = false
        resetRequested()
    }
    function launchMeeting(url) {
        linkCopied = false
        joinFailed = !openMeeting(url)
        return !joinFailed
    }
    function copyMeeting(url) {
        copyField.text = url
        copyField.selectAll()
        copyField.copy()
        copyField.clear()
        linkCopied = true
    }
    // A booking's time: "Friday, November 13 · 3:00 – 3:20 PM", today as "Today".
    function bookingWhen() {
        const start = new Date(booking.start)
        const today = BookingKit.today
        const day = start.toDateString() === today.toDateString() ? qsTr("Today") : BookingKit.dayLong(booking.start)
        return day + " · " + BookingKit.range(BookingKit.minutesOf(start), BookingKit.minutesOf(new Date(booking.end)))
    }
    function schedule(e) {
        if (!e) return ""
        if (e.allDay) {
            const start = new Date(e.startDate + "T12:00:00")
            const last = new Date(e.endDate + "T12:00:00")
            last.setDate(last.getDate() - 1)
            const dates = Format.named("fullDateNoYear", start)
                + (last > start ? " – " + Format.named("monthDay", last) : "")
            return qsTr("%1 · All day").arg(dates)
        }
        const start = new Date(e.startMs), end = new Date(e.endMs)
        const endDay = start.toDateString() === end.toDateString() ? "" : Format.named("monthDay", end) + " "
        const demo12 = MailService.nowMs > 0 && Format.resolvedLanguage === "en"
        const from = demo12 ? Format.locale.toString(start, "h:mm AP") : Format.shortTime(start)
        const to = demo12 ? Format.locale.toString(end, "h:mm AP") : Format.shortTime(end)
        const suffix = to.match(/\s+(AM|PM)$/i)
        const cardFrom = !endDay && suffix && from.endsWith(suffix[0]) ? from.slice(0, -suffix[0].length) : from
        const date = Format.named("fullDateNoYear", start)
        // The pane reads the time in words as the mockup does; the card keeps its quiet line.
        return pane ? qsTr("%1, %2 to %3").arg(date).arg(from).arg(endDay + to) : date + " · " + cardFrom + "–" + endDay + to
    }
    // The pane's guests read their answer as words; the card keeps its status mark.
    function statusText(status) {
        switch (status) {
        case "yes": case "accepted": return qsTr("Yes")
        case "maybe": case "tentative": return qsTr("Maybe")
        case "no": case "declined": return qsTr("No")
        case "organizer": return qsTr("Organizer")
        default: return qsTr("No answer yet")
        }
    }

    spacing: 0

    Loader {
        id: layout
        Layout.fillWidth: true
        sourceComponent: root.pane ? paneLayout : cardLayout
    }
    TextEdit { id: copyField; visible: false }

    // The card's own body: its top row stays in EventDetailsCard for the popup's close button.
    Component {
        id: cardLayout
        ColumnLayout {
            spacing: 7
            TitleBlock {}
            ScheduleLabel {}
            BookingSection {}
            ConflictInset {}
            MeetStatus {}
            LocationRow {}
            JoinFailedRow {}
            NotesLabel {}
            InvitationSection {}
            CardGuests {}
            ResponseSection {}
        }
    }
    // The agenda pane's body, in the mockup's order.
    Component {
        id: paneLayout
        ColumnLayout {
            spacing: 0
            TitleBlock {}
            ScheduleLabel {}
            BookingSection {}
            ConflictInset {}
            MeetStatus {}
            PaneFacts {}
            JoinFailedRow {}
            PaneGuests {}
            PaneNotes {}
            InvitationSection {}
            ResponseSection {}
        }
    }

    component ResponseMark: Item {
        id: mark
        required property string status
        property string person
        readonly property var info: {
            switch (status) {
            case "yes": case "accepted": return ["check", qsTr("Accepted"), Theme.success]
            case "maybe": case "tentative": return ["?", qsTr("Tentative"), Theme.warning]
            case "no": case "declined": return ["x", qsTr("Declined"), Theme.fgMuted]
            case "organizer": return ["star", qsTr("Organizer"), Theme.fgMuted]
            default: return ["clock", qsTr("Awaiting response"), Theme.fgSubtle]
            }
        }
        implicitWidth: 26; implicitHeight: 26
        activeFocusOnTab: true
        Accessible.role: Accessible.StaticText
        Accessible.name: person ? person + " · " + info[1] : info[1]
        Icon { anchors.centerIn: parent; visible: mark.info[0] !== "?"; size: 15; stroke: 2; name: visible ? mark.info[0] : ""; color: mark.info[2] }
        Rectangle {
            visible: mark.info[0] === "?"; anchors.centerIn: parent; width: 14; height: 14; radius: 7
            color: "transparent"; border.color: mark.info[2]
            Label { anchors.centerIn: parent; text: "?"; style: Theme.text.micro; color: mark.info[2] }
        }
        FocusRing { visible: mark.activeFocus; radius: Theme.radiusSm }
        HoverHandler { id: statusHover }
        Tooltip { visible: statusHover.hovered || mark.activeFocus; text: mark.info[1] }
    }

    component TitleBlock: ColumnLayout {
        Layout.fillWidth: true
        spacing: 7
        Label {
            Layout.fillWidth: true
            text: root.event?.title ?? ""
            style: root.pane ? root.paneTitleStyle : Theme.text.title
            font.pixelSize: root.pane ? style.font.pixelSize : Theme.px(24)
            lineHeight: root.pane ? style.lineHeight : Theme.px(30)
            font.strikeout: root.cancelled
            wrapMode: Text.WordWrap
        }
        Label { visible: root.cancelled; text: qsTr("Cancelled"); font.weight: Font.DemiBold }
    }

    component ScheduleLabel: Label {
        Layout.fillWidth: true
        Layout.topMargin: root.pane ? 6 : 0
        text: root.booking ? root.bookingWhen() : root.schedule(root.event)
        style: root.pane ? root.paneWhenStyle : Theme.text.body
        color: Theme.fgMuted
        wrapMode: Text.WordWrap
    }

    component BookingSection: Loader {
        id: bookingLoader
        active: !!root.booking
        visible: active
        Layout.fillWidth: true
        Layout.topMargin: root.pane ? 14 : 0
        sourceComponent: BookingCardSection {
            objectName: "bookingInset"
            width: bookingLoader.width
            booking: root.booking ?? ({})
            joinUrl: root.hasMeeting ? root.meeting : ""
            onJoin: url => root.launchMeeting(url)
            onFinished: text => { root.closeRequested(); root.resetRequested(); root.bookingDone(text) }
            onFailed: text => root.bookingDone(text)
        }
        Connections {
            target: root
            function onResetRequested() { if (bookingLoader.item) bookingLoader.item.mode = "view" }
        }
    }

    component MeetStatus: ColumnLayout {
        visible: !!root.event && (root.event.meetFailed === true || root.event.meetPending === true)
        Layout.fillWidth: true
        Layout.topMargin: root.pane ? 12 : 0
        spacing: 7
        Label {
            visible: !!root.event && root.event.meetFailed === true
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: qsTr("Google could not create the Meet link.")
            color: Theme.warning
        }
        Label {
            visible: !!root.event && root.event.meetPending === true
            text: qsTr("Creating Google Meet link…"); color: Theme.fgMuted
        }
    }

    component ConflictInset: Rectangle {
        id: conflictInset
        objectName: "conflictInset"
        visible: !!root.conflict
        Layout.fillWidth: true
        Layout.topMargin: root.pane ? 18 : 7
        implicitHeight: conflictColumn.implicitHeight + 24
        radius: Theme.radiusLg
        color: Theme.surface
        Accessible.role: Accessible.Grouping
        Accessible.name: root.conflict?.head ?? ""
        ColumnLayout {
            id: conflictColumn
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Icon { name: "alert"; size: 16; color: Theme.warning }
                Label { Layout.fillWidth: true; text: root.conflict?.head ?? ""; style: Theme.text.heading; font.pixelSize: Theme.px(13); wrapMode: Text.WordWrap }
            }
            Label {
                Layout.fillWidth: true; Layout.leftMargin: 24; Layout.topMargin: 2
                text: root.conflict?.body ?? ""
                style: Theme.text.caption; lineHeight: Theme.px(18); color: Theme.fgMuted; wrapMode: Text.WordWrap
            }
            GridLayout {
                visible: (root.conflict?.rows ?? []).length > 0
                Layout.fillWidth: true; Layout.leftMargin: 24; Layout.topMargin: 10
                columns: 3; columnSpacing: 10; rowSpacing: 6
                Accessible.role: Accessible.Table
                Accessible.name: qsTr("What is different")
                Item { Layout.preferredWidth: 48; Layout.minimumWidth: 48; Layout.maximumWidth: 48; implicitHeight: 1 }
                Label { Layout.fillWidth: true; Layout.preferredWidth: 1; text: qsTr("Mine"); style: Theme.text.axis; font.weight: Font.Medium; color: Theme.fgMuted }
                Label { Layout.fillWidth: true; Layout.preferredWidth: 1; text: qsTr("Theirs"); style: Theme.text.axis; font.weight: Font.Medium; color: Theme.fgMuted }
                Repeater {
                    model: (root.conflict?.rows ?? []).reduce((cells, r) => cells.concat([
                        { text: r.label, note: "", muted: true, long: false },
                        { text: r.mine, note: r.mineNote, muted: false, long: r.long },
                        { text: r.theirs, note: r.theirsNote, muted: false, long: r.long }]), [])
                    delegate: ColumnLayout {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: index % 3 !== 0
                        Layout.preferredWidth: index % 3 === 0 ? 48 : 1
                        Layout.alignment: Qt.AlignTop
                        spacing: 0
                        Label {
                            Layout.fillWidth: true
                            text: modelData.text
                            style: Theme.text.caption
                            color: modelData.muted ? Theme.fgMuted : Theme.fg
                            wrapMode: Text.WordWrap
                            maximumLineCount: modelData.long ? 3 : 100
                            elide: Text.ElideRight
                        }
                        Label {
                            visible: modelData.note !== ""
                            Layout.fillWidth: true
                            text: modelData.note
                            style: Theme.text.caption; color: Theme.fgMuted; wrapMode: Text.WordWrap
                        }
                    }
                }
            }
            RowLayout {
                visible: root.refused !== ""
                Layout.fillWidth: true; Layout.leftMargin: 24; Layout.topMargin: 6
                spacing: 8
                Accessible.role: Accessible.AlertMessage
                Accessible.name: refusedLabel.text
                Icon { Layout.alignment: Qt.AlignTop; Layout.topMargin: 1; name: "alert"; size: 14; color: Theme.danger }
                Label {
                    id: refusedLabel
                    Layout.fillWidth: true
                    text: qsTr("%1 refused your version. Use theirs, or edit the event to make a new version.").arg(root.conflict?.provider ?? "")
                    style: Theme.text.caption; lineHeight: Theme.px(18); wrapMode: Text.WordWrap
                }
            }
            Label {
                visible: root.askGuests
                Layout.fillWidth: true; Layout.leftMargin: 24; Layout.topMargin: 10
                text: (root.conflict?.guests ?? 0) === 1 ? qsTr("Send to 1 guest?") : qsTr("Send to %1 guests?").arg(root.conflict?.guests ?? 0)
                style: Theme.text.caption; lineHeight: Theme.px(18); wrapMode: Text.WordWrap
            }
            RowLayout {
                Layout.leftMargin: 24; Layout.topMargin: 10
                spacing: 8
                Button {
                    id: keepButton
                    objectName: "conflictKeep"
                    size: "sm"; variant: "secondary"
                    text: root.askGuests ? qsTr("Send") : qsTr("Keep mine")
                    loading: root.choosing === "keep"
                    loadingLabel: qsTr("Keeping your version…")
                    enabled: root.choosing === "" && root.refused === ""
                    tooltip: root.refused !== "" ? root.refused : ""
                    onClicked: {
                        if (root.conflict?.kind === "deleted" && (root.conflict?.guests ?? 0) > 0 && !root.askGuests) {
                            root.askGuests = true
                            return
                        }
                        root.askGuests = false
                        root.choosing = "keep"
                        root.keepRequested()
                    }
                }
                Button {
                    objectName: "conflictTheirs"
                    size: "sm"; variant: "secondary"
                    text: root.askGuests ? qsTr("Cancel") : qsTr("Use %1’s").arg(root.conflict?.provider ?? "")
                    loading: root.choosing === "theirs"
                    loadingLabel: qsTr("Using their version…")
                    enabled: root.choosing === ""
                    onClicked: {
                        if (root.askGuests) {
                            root.askGuests = false
                            return
                        }
                        root.choosing = "theirs"
                        root.useProviderRequested()
                    }
                }
            }
        }
    }

    component LocationRow: RowLayout {
        id: placeRow
        visible: (placeLabel.text.length > 0 || root.hasMeeting) && !root.booking
        Layout.fillWidth: true
        Layout.minimumHeight: root.pane ? 36 : 0
        Layout.topMargin: root.pane ? 0 : 6
        spacing: root.pane ? 12 : 7
        Icon {
            visible: placeLabel.text.length > 0
            name: "map-pin"
            size: root.pane ? 16 : 15
            color: root.pane ? Theme.fgSubtle : Theme.fgMuted
        }
        Label {
            id: placeLabel
            Layout.fillWidth: true
            text: root.event?.location ?? ""
            style: root.pane ? Theme.text.row : Theme.text.body
            wrapMode: Text.WordWrap
        }
        Button {
            visible: root.hasMeeting
            size: "sm"; variant: "primary"; icon.name: "external"
            text: root.event?.meetingProvider ? qsTr("Join %1").arg(root.event.meetingProvider) : qsTr("Join meeting")
            onClicked: root.launchMeeting(root.meeting)
        }
    }

    component JoinFailedRow: RowLayout {
        visible: root.joinFailed && root.hasMeeting
        Layout.fillWidth: true
        Layout.topMargin: root.pane ? 8 : 0
        spacing: root.pane ? 8 : 5
        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.fgMuted
            text: root.linkCopied ? qsTr("Meeting link copied.") : qsTr("Could not open the meeting.")
        }
        Button {
            text: qsTr("Copy link"); size: "sm"; variant: "ghost"
            onClicked: root.copyMeeting(root.meeting)
        }
    }

    // .facts: the location, then the calendar and account, with the line under them.
    component PaneFacts: ColumnLayout {
        visible: factsLocation.visible || root.accountLine.length > 0
        Layout.fillWidth: true
        Layout.topMargin: 18
        spacing: 0
        LocationRow { id: factsLocation }
        RowLayout {
            visible: root.accountLine.length > 0
            Layout.fillWidth: true
            Layout.minimumHeight: 36
            spacing: 12
            Item {
                Layout.preferredWidth: 16; Layout.minimumWidth: 16; Layout.maximumWidth: 16
                implicitWidth: 16; implicitHeight: 16
                AccountMark {
                    anchors.centerIn: parent
                    tone: root.event?.tone ?? 1
                    color: root.markColor
                    dotSize: 8
                }
            }
            Label {
                Layout.fillWidth: true
                style: Theme.text.row
                elide: Text.ElideRight
                text: root.accountLine
            }
        }
        Rectangle {
            objectName: "paneFactsRule"
            Layout.fillWidth: true; Layout.topMargin: 12; implicitHeight: 1; color: Theme.line
            visible: (root.guests.length > 0 && !root.booking) || (root.event?.notes ?? "").length > 0
        }
    }

    component GuestList: ColumnLayout {
        Layout.fillWidth: true
        spacing: root.pane ? 0 : 7
        Repeater {
            model: root.guests
            delegate: RowLayout {
                id: guestRow
                required property var modelData
                Layout.fillWidth: true
                Layout.minimumHeight: root.pane ? 38 : 0
                spacing: root.pane ? 12 : 8
                SenderPhoto {
                    id: guestPhoto
                    accountId: root.event?.accountId ?? -1
                    email: modelData.email || (modelData.name.includes("@") ? modelData.name : "")
                    gravatar: root.gravatar
                    faces: root.senderFaces
                }
                Avatar { size: root.pane ? 28 : 22; name: modelData.name; photoSource: guestPhoto.source }
                Label {
                    Layout.fillWidth: true
                    text: modelData.isSelf ? qsTr("%1 (you)").arg(modelData.name) : modelData.name
                    style: root.pane ? Theme.text.row : Theme.text.body
                    elide: Text.ElideRight
                }
                ResponseMark { visible: !root.pane; status: modelData.status; person: modelData.name }
                Label {
                    visible: root.pane
                    style: Theme.text.caption
                    color: Theme.fgSubtle
                    text: root.statusText(modelData.status)
                    Accessible.role: Accessible.StaticText
                    Accessible.name: modelData.name ? modelData.name + " · " + text : text
                }
            }
        }
    }

    component PaneGuests: ColumnLayout {
        visible: root.guests.length > 0 && !root.booking
        Layout.fillWidth: true
        spacing: 0
        Label {
            Layout.topMargin: 14
            Layout.bottomMargin: 6
            style: Theme.text.caption
            color: Theme.fgSubtle
            text: root.guests.length === 1 ? qsTr("1 guest") : qsTr("%1 guests").arg(root.guests.length)
        }
        GuestList {}
    }

    component NotesLabel: Label {
        visible: text.length > 0
        Layout.fillWidth: true
        Layout.topMargin: root.pane ? 16 : 0
        Layout.alignment: Qt.AlignLeft
        Layout.maximumWidth: root.pane ? Math.floor(noteMetrics.ch * 60) : Number.POSITIVE_INFINITY
        wrapMode: Text.WordWrap
        color: Theme.fgMuted
        lineHeight: root.pane ? root.noteLineHeight : Theme.text.body.lineHeight
        text: root.event?.notes ?? ""
    }

    StyleMetrics { id: noteMetrics; style: Theme.text.body }

    component PaneNotes: ColumnLayout {
        visible: notesLabel.text.length > 0
        Layout.fillWidth: true
        spacing: 0
        Rectangle {
            visible: root.guests.length > 0 && !root.booking
            Layout.fillWidth: true; Layout.topMargin: 14; implicitHeight: 1; color: Theme.line
        }
        NotesLabel { id: notesLabel }
    }

    component InvitationSection: ColumnLayout {
        visible: (root.event?.invitationDetails ?? "") !== ""
        Layout.fillWidth: true
        Layout.topMargin: root.pane ? 12 : 0
        spacing: 0
        Button {
            objectName: "calendarInvitationToggle"
            Layout.alignment: Qt.AlignLeft
            variant: "ghost"; size: "sm"
            text: qsTr("Invitation details")
            icon.name: "chevron-right"
            iconRotation: 90 * invitationBody.progress
            Accessible.description: root.invitationExpanded ? qsTr("Expanded") : qsTr("Collapsed")
            onClicked: root.invitationExpanded = !root.invitationExpanded
        }
        Disclosure {
            id: invitationBody
            objectName: "calendarInvitationBody"
            Layout.fillWidth: true
            expanded: root.invitationExpanded
            animate: root.animate
            topInset: 7
            sourceComponent: Label {
                wrapMode: Text.WordWrap
                color: Theme.fgMuted
                text: {
                    const details = root.event?.invitationDetails ?? ""
                    const summary = root.event?.notes ?? ""
                    return summary && details.startsWith(summary) ? details.slice(summary.length).trim() : details
                }
            }
        }
    }

    component CardGuests: ColumnLayout {
        visible: root.guests.length > 0 && !root.booking
        Layout.fillWidth: true
        spacing: 0
        Rectangle { Layout.topMargin: 8; Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
        Button {
            Layout.topMargin: 7
            objectName: "calendarGuestsToggle"
            variant: "ghost"; size: "sm"
            text: root.guests.length === 1 ? qsTr("1 guest") : qsTr("%1 guests").arg(root.guests.length)
            icon.name: "chevron-right"
            iconRotation: 90 * guestsBody.progress
            Accessible.description: root.guestsExpanded ? qsTr("Expanded") : qsTr("Collapsed")
            onClicked: root.guestsExpanded = !root.guestsExpanded
        }
        Component { id: guestListComponent; GuestList {} }
        Disclosure {
            id: guestsBody
            objectName: "calendarGuestsBody"
            Layout.fillWidth: true
            expanded: root.guestsExpanded && root.guests.length > 0
            animate: root.animate
            topInset: 7
            sourceComponent: guestListComponent
        }
    }

    component ResponseSection: RowLayout {
        visible: root.event?.role === "guest" && !root.cancelled && (!root.pane || !root.event?.canRespond)
        Layout.topMargin: root.pane ? 12 : 6
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: qsTr("Your response") }
        ResponseMark { visible: !root.event?.canRespond; status: root.event?.response ?? ""; person: qsTr("Your response") }
        Repeater {
            model: !root.pane && root.event?.canRespond ? root.responseChoices : []
            Button {
                required property var modelData
                readonly property bool selected: root.event?.response === modelData.response
                size: "sm"; variant: selected ? "secondary" : "ghost"
                text: modelData.label; icon.name: selected ? "check" : ""
                Accessible.name: qsTr("Respond %1").arg(text)
                Accessible.checkable: true; Accessible.checked: selected
                onClicked: if (!selected) root.actionRequested(modelData.verb)
            }
        }
    }
}
