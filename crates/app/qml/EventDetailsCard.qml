import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Hyperbox
import Hyperbox.Ui

CalendarPopover {
    id: card
    objectName: "eventDetailsCard"
    property var event: null
    // The calendar's color; without one, the account's.
    property color markColor: "transparent"
    property alias guestsExpanded: content.guestsExpanded
    property bool gravatar: false
    property string senderFaces: "initials"
    property var openMeeting: url => Qt.openUrlExternally(url)
    property alias joinFailed: content.joinFailed
    property alias linkCopied: content.linkCopied
    signal editRequested(var occurrence)
    signal actionRequested(string action)
    // The person's choice on a conflict of this event.
    signal keepRequested()
    signal useProviderRequested()
    signal dismissed()
    // A booking (booking.md H-5): the page finds it for the event; its buttons open the
    // booking's detail with that action ("cancel", "reschedule", "ask", "").
    property var bookingFor: event => null
    readonly property var booking: bookingFor(event)
    signal bookingRequested(string id, string action)
    // A host action on the booking finished (or failed): its text, for a toast.
    signal bookingDone(string text)
    readonly property var conflict: event?.conflict ?? null
    // "" | "keep" | "theirs": the choice that runs. `refused`: the provider's reason for
    // refusing "Keep mine" (the conflict stays open). `askGuests`: "Keep mine" over a delete
    // asks first, as an edit with guests does.
    property alias choosing: content.choosing
    property alias refused: content.refused
    property alias askGuests: content.askGuests
    readonly property var guests: event?.guests ?? []
    readonly property bool cancelled: event?.cancelled === true
    property alias invitationExpanded: content.invitationExpanded
    readonly property string meeting: event?.joinUrl ?? ""
    readonly property bool hasMeeting: !cancelled && /^https:\/\/[^\s]+$/i.test(meeting)
    function launchMeeting(url) {
        return content.launchMeeting(url)
    }
    function copyMeeting(url) {
        content.copyMeeting(url)
    }
    function showFor(anchor, occurrence, point = null) {
        anchorPoint = point
        anchorItem = anchor
        event = occurrence
        content.reset()
        body.contentY = 0
        place()
        open()
    }
    // A booking's time: "Friday, November 13 · 3:00 – 3:20 PM", today as "Today".
    function bookingWhen() {
        return content.bookingWhen()
    }
    function schedule(e) {
        return content.schedule(e)
    }

    padding: 0
    width: Math.min(364, (parent?.width ?? 380) - 16)
    height: Math.min(column.implicitHeight + 30, (parent?.height ?? 800) - 16)
    // Keep the header under the pointer as a disclosure changes the card height.
    // Move only as far as the screen edge requires.
    focus: true
    modal: false
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
    onOpened: closeButton.forceActiveFocus(Qt.PopupFocusReason)
    onClosed: {
        if (anchorItem && anchorItem.visible) anchorItem.forceActiveFocus(Qt.PopupFocusReason)
        anchorItem = null
        event = null
        dismissed()
    }
    KeyAction { action: "calendar.editEvent"; enabled: card.opened && !!card.event?.editable; onActivated: card.editRequested(card.event) }
    background: Surface {
        radius: Theme.radiusXl
        level: Theme.shadow.popover
        color: Theme.surfaceRaised
    }
    enter: Transition {
        ParallelAnimation {
            OpacityAnimator { from: 0; to: 1; duration: Theme.fade(Theme.duration.base); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easing.enter }
            XAnimator { target: card.contentItem; from: card.leftOfAnchor ? 4 : -4; to: 0; duration: Theme.duration.base * Theme.motionScale; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easing.enter }
        }
    }
    exit: Transition { OpacityAnimator { from: 1; to: 0; duration: Theme.fade(Theme.duration.exit); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.easing.exit } }
    contentItem: Flickable {
        id: body
        clip: true
        contentWidth: width
        contentHeight: column.implicitHeight + 30
        boundsBehavior: Flickable.StopAtBounds
        // As on the event itself. The delete key of a Mac laptop sends Backspace.
        Keys.onPressed: event => {
            if (!deleteButton.visible || !card.event?.editable || ![Qt.Key_Delete, Qt.Key_Backspace].includes(event.key)) return
            event.accepted = true
            card.actionRequested("delete")
        }
        ColumnLayout {
            id: column
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 22; rightMargin: 22; topMargin: 14 }
            spacing: 7
            RowLayout {
                Layout.fillWidth: true
                AccountMark { tone: card.event?.tone ?? 1; color: card.markColor; dotSize: 8 }
                Label {
                    Layout.fillWidth: true
                    text: [card.event?.calendar, card.event?.account].filter((name, i, names) => name && names.indexOf(name) === i).join(" · ")
                    style: Theme.text.caption
                    elide: Text.ElideRight
                }
                IconButton {
                    visible: (card.event?.editable ?? false) && !card.booking
                    size: "sm"; icon.name: "pencil"; kbd: Keymap.hint("calendar.editEvent")
                    text: card.event?.recurringInstance ? qsTr("Edit this occurrence") : qsTr("Edit event")
                    onClicked: card.editRequested(card.event)
                }
                IconButton {
                    id: deleteButton
                    visible: (!!card.event?.editable || !!card.event?.canRemove) && !card.cancelled && !card.booking
                    size: "sm"; icon.name: "trash"
                    text: card.event?.editable ? qsTr("Delete event") : qsTr("Remove from my calendar")
                    onClicked: card.actionRequested(card.event?.editable ? "delete" : "remove")
                }
                IconButton {
                    id: closeButton
                    size: "sm"
                    text: qsTr("Close event details")
                    icon.name: "x"
                    kbd: "Esc"
                    onClicked: card.close()
                }
            }
            EventDetailsContent {
                id: content
                Layout.fillWidth: true
                pane: false
                animate: card.opened
                event: card.event
                markColor: card.markColor
                gravatar: card.gravatar
                senderFaces: card.senderFaces
                booking: card.booking
                openMeeting: card.openMeeting
                onActionRequested: action => card.actionRequested(action)
                onKeepRequested: card.keepRequested()
                onUseProviderRequested: card.useProviderRequested()
                onBookingDone: text => card.bookingDone(text)
                onCloseRequested: card.close()
            }
        }
    }
}
