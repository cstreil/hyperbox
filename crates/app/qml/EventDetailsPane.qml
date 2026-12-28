import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Hyperbox
import Hyperbox.Ui

// The details of the selected event in the agenda's right pane: a 48 px toolbar, the event's body
// scrolling between the toolbar and the answer bar, and the fixed answer bar at the bottom.
// With no event it is a quiet empty state. The page owns selection; `focusFirst(reason)` places
// F6 in the pane at its first toolbar action.
ColumnLayout {
    id: pane
    objectName: "eventDetailsPane"

    property var event: null
    // The calendar's color; without one, the account's.
    property color markColor: "transparent"
    property bool gravatar: false
    property string senderFaces: "initials"
    property var bookingFor: event => null
    property var openMeeting: url => Qt.openUrlExternally(url)
    // The page binds the selected event's place in the list; the toolbar keeps them off unless it
    // asks for steps.
    property bool canStepPrevious: false
    property bool canStepNext: false
    property alias choosing: content.choosing
    property alias refused: content.refused
    property alias askGuests: content.askGuests
    property alias guestsExpanded: content.guestsExpanded
    property alias invitationExpanded: content.invitationExpanded
    property alias joinFailed: content.joinFailed
    property alias linkCopied: content.linkCopied
    readonly property var booking: bookingFor(event)
    readonly property var conflict: event?.conflict ?? null
    readonly property var guests: event?.guests ?? []
    readonly property bool cancelled: event?.cancelled === true
    readonly property string meeting: event?.joinUrl ?? ""
    readonly property bool hasMeeting: !cancelled && /^https:\/\/[^\s]+$/i.test(meeting)
    readonly property bool canAnswer: event?.role === "guest" && !cancelled && !!event?.canRespond
    readonly property var responseChoices: [
        { label: qsTr("Yes"), response: "yes", verb: "accepted" },
        { label: qsTr("Maybe"), response: "maybe", verb: "tentative" },
        { label: qsTr("No"), response: "no", verb: "declined" }
    ]
    readonly property alias flickable: scroll
    property string shownKey: ""

    signal editRequested(var occurrence)
    signal actionRequested(string action)
    signal keepRequested()
    signal useProviderRequested()
    signal bookingRequested(string id, string action)
    signal bookingDone(string text)
    signal moreRequested(Item anchor)
    signal stepRequested(int step)

    function launchMeeting(url) {
        return content.launchMeeting(url)
    }
    function copyMeeting(url) {
        content.copyMeeting(url)
    }
    function bookingWhen() {
        return content.bookingWhen()
    }
    function schedule(e) {
        return content.schedule(e)
    }
    // F6 lands on the first action the toolbar shows; with no event there is nowhere to go.
    function focusFirst(reason = Qt.TabFocusReason) {
        if (!event) return
        if (editButton.visible && editButton.enabled) { editButton.forceActiveFocus(reason); return }
        if (deleteButton.visible && deleteButton.enabled) { deleteButton.forceActiveFocus(reason); return }
        if (moreButton.visible && moreButton.enabled) { moreButton.forceActiveFocus(reason); return }
        if (scroll.visible) scroll.forceActiveFocus(reason)
    }
    function syncEvent() {
        const key = event?.key ?? ""
        if (key === shownKey) return
        shownKey = key
        if (content) content.reset()
        if (scroll) scroll.contentY = 0
    }
    function inside(item, ancestor) {
        for (let p = item; p; p = p.parent)
            if (p === ancestor) return true
        return false
    }
    // A Tab onto a control below the fold scrolls it in, with room around it (ReaderPane.reveal).
    function reveal(item) {
        if (!item || !scroll.contentItem || !inside(item, scroll.contentItem)) return
        if (item.focusReason !== Qt.TabFocusReason && item.focusReason !== Qt.BacktabFocusReason) return
        const top = item.mapToItem(scroll.contentItem, 0, 0).y - 24
        const below = top + item.height + 48 - (scroll.contentY + scroll.height)
        if (top < scroll.contentY) scroller.scrollBy(scroll.contentY - top)
        else if (below > 0) scroller.scrollBy(-Math.min(below, top - scroll.contentY))
    }

    onEventChanged: Qt.callLater(pane.syncEvent)
    Component.onCompleted: shownKey = event?.key ?? ""
    Connections {
        target: pane.Window.window
        function onActiveFocusItemChanged() {
            const item = pane.Window.activeFocusItem
            if (item) pane.reveal(item)
        }
    }

    spacing: 0
    clip: true
    Layout.fillWidth: true
    Layout.fillHeight: true

    // .det .head: 48 px, padding 0 10px 0 22px, gap 2px.
    RowLayout {
        id: toolbar
        visible: !!pane.event
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        Layout.leftMargin: 22
        Layout.rightMargin: 10
        spacing: 2
        Accessible.role: Accessible.ToolBar
        Accessible.name: qsTr("Event actions")

        IconButton {
            id: editButton
            objectName: "eventEditButton"
            visible: (pane.event?.editable ?? false) && !pane.booking
            size: "sm"; icon.name: "pencil"; kbd: Keymap.hint("calendar.editEvent")
            text: pane.event?.recurringInstance ? qsTr("Edit this occurrence") : qsTr("Edit event")
            onClicked: pane.editRequested(pane.event)
        }
        IconButton {
            id: deleteButton
            objectName: "eventDeleteButton"
            visible: (!!pane.event?.editable || !!pane.event?.canRemove) && !pane.cancelled && !pane.booking
            size: "sm"; icon.name: "trash"
            text: pane.event?.editable ? qsTr("Delete event") : qsTr("Remove from my calendar")
            onClicked: pane.actionRequested(pane.event?.editable ? "delete" : "remove")
        }
        Item { Layout.fillWidth: true }
        IconButton {
            id: moreButton
            objectName: "eventMoreButton"
            size: "sm"; icon.name: "more"
            text: qsTr("More actions")
            onClicked: pane.moreRequested(moreButton)
        }
    }

    Flickable {
        id: scroll
        objectName: "eventDetailsScroll"
        visible: !!pane.event
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: content.implicitHeight + 34
        boundsBehavior: Flickable.StopAtBounds
        acceptedButtons: Qt.NoButton
        Keys.onPressed: event => scroller.key(event)
        function readingKey(event) { scroller.key(event) }

        WheelScroller {
            id: scroller
            flickable: scroll
            overscroll: true
        }
        T.ScrollBar.vertical: ScrollBar {
            id: scrollBar
            scrolling: scroller.scrolling
        }

        EventDetailsContent {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 32; rightMargin: 32; topMargin: 10 }
            pane: true
            animate: true
            event: pane.event
            markColor: pane.markColor
            gravatar: pane.gravatar
            senderFaces: pane.senderFaces
            booking: pane.booking
            openMeeting: pane.openMeeting
            onActionRequested: action => pane.actionRequested(action)
            onKeepRequested: pane.keepRequested()
            onUseProviderRequested: pane.useProviderRequested()
            onBookingDone: text => pane.bookingDone(text)
        }
    }

    // .answer: 46 px, radius 12, the quiet field; 12 px above and 16 px below, 20 px at the sides.
    Rectangle {
        id: answerBar
        objectName: "eventAnswerBar"
        visible: pane.canAnswer
        Layout.fillWidth: true
        Layout.leftMargin: 20
        Layout.rightMargin: 20
        Layout.topMargin: 12
        Layout.bottomMargin: 16
        implicitHeight: 46
        radius: Theme.radiusLg
        color: Theme.surfaceHover
        Accessible.role: Accessible.Grouping
        Accessible.name: qsTr("Your response")

        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 8; topMargin: 8; bottomMargin: 8 }
            spacing: 6
            Label {
                Layout.fillWidth: true
                Layout.fillHeight: true
                verticalAlignment: Text.AlignVCenter
                style: Theme.text.control
                color: Theme.fgSubtle
                text: qsTr("Going?")
            }
            Repeater {
                model: pane.responseChoices
                delegate: AnswerButton {
                    required property var modelData
                    label: modelData.label
                    response: modelData.response
                    verb: modelData.verb
                }
            }
        }
    }

    Item {
        id: emptyState
        objectName: "eventDetailsEmpty"
        visible: !pane.event
        Layout.fillWidth: true
        Layout.fillHeight: true

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Theme.space2
            Icon { Layout.alignment: Qt.AlignHCenter; name: "calendar"; size: 24; color: Theme.fgSubtle }
            Label {
                Layout.alignment: Qt.AlignHCenter
                style: Theme.text.body
                color: Theme.fgSubtle
                text: qsTr("Select an event to see its details")
            }
        }
    }

    // The answer bar's choices: 30 px high, 14 px sides, 500 weight; the chosen one is the fg
    // fill with the sheet's text (mockup .answer button).
    component AnswerButton: T.AbstractButton {
        id: choice
        required property string label
        required property string response
        required property string verb
        objectName: "eventAnswer" + response
        text: label
        readonly property bool selected: pane.event?.response === response
        implicitWidth: Math.round(Math.max(implicitBackgroundWidth + leftInset + rightInset,
                                           implicitContentWidth + leftPadding + rightPadding))
        implicitHeight: Math.round(Math.max(implicitBackgroundHeight + topInset + bottomInset,
                                            implicitContentHeight + topPadding + bottomPadding))
        leftPadding: 14; rightPadding: 14
        topPadding: 0; bottomPadding: 0
        hoverEnabled: true
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("Respond %1").arg(label)
        Accessible.checkable: true
        Accessible.checked: selected
        onClicked: if (!selected) pane.actionRequested(verb)
        contentItem: Label {
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            style: Theme.text.label
            color: choice.selected ? Theme.pageGround : choice.down || choice.hovered ? Theme.fg : Theme.fgMuted
            text: choice.text
        }
        background: Rectangle {
            implicitHeight: 30
            radius: Theme.radiusMd
            color: choice.selected ? Theme.fg
                 : choice.down ? Theme.surfacePressed
                 : choice.hovered ? Theme.surfaceSelected : "transparent"
            FocusRing { visible: choice.visualFocus; radius: parent.radius }
            StateFade on color { instant: () => choice.hovered || choice.down }
        }
    }
}
