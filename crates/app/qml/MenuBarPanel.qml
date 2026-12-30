import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Hyperbox.Ui

// The panel under the menu bar item (macOS, docs/adr/fork-0005): the unread mail and what is left
// of today, as the widget in Omarchy's bar shows them (data/omarchy-bar/Panel.qml). A choice opens
// it in Hyperbox. The window around it is Main's; the platform shows and places it.
//     MenuBarPanel { line: OmarchyBar.line; onAsked: request => …; onDismissed: … }
FocusScope {
    id: root

    // What the feed sent last (OmarchyBar.line), one JSON object; empty before the first.
    property string line: ""
    readonly property var feed: line === "" ? null : JSON.parse(line)
    readonly property bool ready: !!feed && !feed.setup
    readonly property bool calendars: ready && feed.calendars
    readonly property int unread: ready ? feed.unread : 0
    readonly property var threads: ready ? feed.threads : []
    readonly property var today: calendars ? feed.today : []
    // Dots tell the accounts apart, so one account has none.
    readonly property bool dots: ready && feed.accounts > 1
    // The feed's time: the demo runs at its own.
    property double clock: Date.now()
    readonly property double now: clock + (feed?.ahead ?? 0)
    // The event that runs or comes next: the first timed one, as they are in order.
    readonly property int nextEvent: today.find(e => !e.allDay)?.id ?? -1

    // A request for the feed (OmarchyBar.ask), as the Omarchy widget sends it.
    signal asked(var request)
    signal dismissed()

    function choose(request) {
        asked(request)
        dismissed()
    }

    // The panel opens: nothing is chosen, and the time is right.
    function reset() {
        clock = Date.now()
        flick.contentY = 0
        keys.forceActiveFocus()
    }

    // Everything the keys reach, in the order of the panel.
    function stops(item = root) {
        if (!item.visible) return []
        if (item.panelChoice) return [item]
        return [].concat(...[...item.children].map(child => stops(child)))
    }
    function move(step) {
        const all = stops()
        const at = all.findIndex(i => i.activeFocus)
        const next = all[at < 0 ? (step > 0 ? 0 : all.length - 1) : Math.max(0, Math.min(all.length - 1, at + step))]
        next?.forceActiveFocus(Qt.TabFocusReason)
        reveal(next)
    }
    function reveal(item) {
        if (!item) return
        for (let up = item; up; up = up.parent) {
            if (up !== flick.contentItem) continue
            const top = item.mapToItem(flick.contentItem, 0, 0).y
            const most = Math.max(0, flick.contentHeight - flick.height)
            if (top < flick.contentY) flick.contentY = Math.max(0, top - Theme.space2)
            else if (top + item.height > flick.contentY + flick.height)
                flick.contentY = Math.min(most, top + item.height + Theme.space2 - flick.height)
            return
        }
    }

    function eventNote(e) {
        if (e.allDay || e.id !== nextEvent) return ""
        if (e.start <= now) return qsTr("now")
        const minutes = Math.ceil((e.start - now) / 60000)
        return minutes === 1 ? qsTr("in 1 minute") : minutes <= 60 ? qsTr("in %1 minutes").arg(minutes) : ""
    }

    implicitWidth: Theme.px(360)
    implicitHeight: page.implicitHeight

    Timer {
        interval: 15000
        repeat: true
        running: root.visible && (root.Window.window?.visible ?? false)
        onTriggered: root.clock = Date.now()
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusLg
        color: Theme.surfaceRaised
        border.width: 1
        border.color: Theme.line
    }

    // Holds the focus while nothing is chosen; the keys of a chosen row come up to it. No
    // FocusScope: that would give the focus back to the row chosen last.
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Accessible.role: Accessible.Pane
        Accessible.name: qsTr("Hyperbox")
        // The letters work only here, as a menu's do.
        Keys.onPressed: event => {
            const plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
            const back = event.key === Qt.Key_Backtab
            if (event.key === Qt.Key_Escape) root.dismissed()
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) root.move(1)
            else if (event.key === Qt.Key_Up || back) root.move(-1)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.stops().find(i => i.activeFocus)?.click()
            else if (plain && root.ready && event.key === Qt.Key_N) root.choose({ "do": "compose" })
            else if (plain && root.ready && event.key === Qt.Key_C) root.choose({ "do": "calendar" })
            else if (plain && root.ready && event.key === Qt.Key_M) root.choose({ "do": "mail" })
            else return
            event.accepted = true
        }

        ColumnLayout {
            id: page
            anchors.fill: parent
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.margins: Theme.space3
                Layout.leftMargin: Theme.space4
                spacing: Theme.space3
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Label {
                        Layout.fillWidth: true
                        style: Theme.text.heading
                        elide: Text.ElideRight
                        text: qsTr("Hyperbox")
                    }
                    Label {
                        objectName: "panelState"
                        Layout.fillWidth: true
                        style: Theme.text.caption
                        color: Theme.fgMuted
                        elide: Text.ElideRight
                        text: !root.feed ? "" : root.feed.setup ? qsTr("Add an account in Hyperbox")
                            : root.unread > 0 ? qsTr("%Ln unread", "", root.unread) : qsTr("No unread mail")
                    }
                }
                ChoiceButton {
                    objectName: "panelCompose"
                    visible: root.ready
                    icon.name: "pencil"
                    text: qsTr("New Message")
                    onClicked: root.choose({ "do": "compose" })
                }
            }

            Rule { visible: root.ready && flick.visible }

            Flickable {
                id: flick
                objectName: "panelList"
                visible: root.threads.length > 0 || root.calendars
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredHeight: list.implicitHeight
                contentWidth: width
                contentHeight: list.implicitHeight
                clip: true
                interactive: false
                T.ScrollBar.vertical: ScrollBar { scrolling: scroller.scrolling }

                ColumnLayout {
                    id: list
                    width: flick.width
                    spacing: 0

                    SectionTitle { visible: root.threads.length > 0; text: qsTr("Unread") }
                    Repeater {
                        model: root.threads
                        ChoiceRow {
                            required property var modelData
                            objectName: "panelThread"
                            dot: root.dots ? modelData.color ?? "" : ""
                            title: modelData.from
                            note: Format.mailTime(modelData.date / 1000, root.now)
                            detail: modelData.subject || qsTr("No subject")
                            onClicked: root.choose({ "do": "thread", id: modelData.id, account: modelData.account })
                        }
                    }
                    ChoiceRow {
                        readonly property int more: root.unread - root.threads.length
                        objectName: "panelMoreThreads"
                        visible: root.threads.length > 0 && more > 0
                        detail: qsTr("%Ln more unread", "", more)
                        onClicked: root.choose({ "do": "inbox" })
                    }

                    Rule {
                        visible: root.threads.length > 0 && root.calendars
                        Layout.topMargin: Theme.space2
                    }

                    SectionTitle { visible: root.calendars; text: qsTr("Today") }
                    Repeater {
                        model: root.today
                        EventRow {}
                    }
                    Note { visible: root.calendars && root.today.length === 0; text: qsTr("Nothing more today") }
                    Note {
                        readonly property int more: root.calendars ? root.feed.more : 0
                        visible: more > 0
                        text: more === 1 ? qsTr("1 more event") : qsTr("%1 more events").arg(Format.exactCount(more))
                    }
                    SectionTitle { visible: root.calendars && !!root.feed.tomorrow; text: qsTr("Tomorrow") }
                    Repeater {
                        model: root.calendars && root.feed.tomorrow ? [root.feed.tomorrow] : []
                        EventRow {}
                    }
                    Item { Layout.preferredHeight: Theme.space2 }
                }
                WheelScroller { id: scroller; flickable: flick }
            }

            Rule {}

            RowLayout {
                Layout.fillWidth: true
                Layout.margins: Theme.space3
                spacing: Theme.space2
                uniformCellSizes: true
                // Nothing to show yet, or no account: the app itself.
                ChoiceButton {
                    objectName: "panelOpen"
                    visible: !root.ready
                    Layout.fillWidth: true
                    text: qsTr("Open Hyperbox")
                    onClicked: root.choose({ "do": "open" })
                }
                ChoiceButton {
                    objectName: "panelMail"
                    visible: root.ready
                    Layout.fillWidth: true
                    text: qsTr("Mail")
                    onClicked: root.choose({ "do": "mail" })
                }
                ChoiceButton {
                    objectName: "panelCalendar"
                    visible: root.ready
                    Layout.fillWidth: true
                    text: qsTr("Calendar")
                    onClicked: root.choose({ "do": "calendar" })
                }
            }
        }
    }

    component Rule: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.line
    }

    component SectionTitle: Label {
        Layout.fillWidth: true
        Layout.topMargin: Theme.space3
        Layout.bottomMargin: Theme.space1
        Layout.leftMargin: Theme.space4
        Layout.rightMargin: Theme.space4
        style: Theme.text.labelSm
        color: Theme.fgMuted
        elide: Text.ElideRight
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }

    component Note: Label {
        Layout.fillWidth: true
        Layout.leftMargin: Theme.space4
        Layout.rightMargin: Theme.space4
        Layout.topMargin: Theme.space1
        Layout.bottomMargin: Theme.space1
        style: Theme.text.row
        color: Theme.fgMuted
        elide: Text.ElideRight
    }

    component ChoiceButton: Button {
        readonly property bool panelChoice: true
        size: "sm"
        onCard: true
    }

    // One or two lines that open their choice.
    component ChoiceRow: T.AbstractButton {
        id: row
        readonly property bool panelChoice: true
        property string dot: ""
        property string lead: ""
        property string title: ""
        property string note: ""
        // Before the detail, in the accent color.
        property string soon: ""
        property string detail: ""

        Layout.fillWidth: true
        Layout.leftMargin: Theme.space2
        Layout.rightMargin: Theme.space2
        focusPolicy: Qt.TabFocus
        hoverEnabled: true
        leftPadding: Theme.space2
        rightPadding: Theme.space2
        topPadding: 5
        bottomPadding: 5
        implicitWidth: implicitContentWidth + leftPadding + rightPadding
        implicitHeight: implicitContentHeight + topPadding + bottomPadding
        Accessible.role: Accessible.Button
        Accessible.name: [lead, title, soon, detail, note].filter(t => t !== "").join(", ")

        background: Rectangle {
            radius: Theme.radiusMd
            color: row.down || row.activeFocus ? Theme.surfaceRaisedSelected
                : row.hovered ? Theme.surfaceRaisedHover : "transparent"
        }

        contentItem: RowLayout {
            spacing: Theme.space2
            Label {
                visible: row.lead !== ""
                Layout.preferredWidth: Theme.px(68)
                Layout.minimumWidth: Theme.px(68)
                Layout.maximumWidth: Theme.px(68)
                Layout.alignment: Qt.AlignTop
                style: Theme.text.row
                color: Theme.fgMuted
                elide: Text.ElideRight
                text: row.lead
            }
            Rectangle {
                visible: row.dot !== ""
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: Math.round((Theme.text.row.lineHeight - height) / 2)
                implicitWidth: 7
                implicitHeight: 7
                radius: 3.5
                color: row.dot !== "" ? row.dot : "transparent"
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                RowLayout {
                    visible: row.title !== ""
                    Layout.fillWidth: true
                    spacing: Theme.space2
                    Label {
                        Layout.fillWidth: true
                        style: Theme.text.row
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        text: row.title
                    }
                    Label {
                        visible: text !== ""
                        style: Theme.text.caption
                        color: Theme.fgMuted
                        text: row.note
                    }
                }
                RowLayout {
                    visible: row.soon !== "" || row.detail !== ""
                    Layout.fillWidth: true
                    spacing: Theme.space2
                    Label {
                        visible: text !== ""
                        style: Theme.text.row
                        color: Theme.accent
                        text: row.soon
                    }
                    Label {
                        Layout.fillWidth: true
                        style: Theme.text.row
                        color: Theme.fgMuted
                        elide: Text.ElideRight
                        text: row.detail
                    }
                }
            }
        }
    }

    // An event, with its Join button beside it: two choices, so the row does not hold the button.
    component EventRow: RowLayout {
        id: event
        required property var modelData
        Layout.fillWidth: true
        spacing: 0
        ChoiceRow {
            objectName: "panelEvent"
            Layout.rightMargin: join.visible ? 0 : Theme.space2
            dot: root.dots ? event.modelData.color : ""
            lead: event.modelData.allDay ? qsTr("All day") : Format.shortTime(event.modelData.start)
            title: event.modelData.title || qsTr("No title")
            soon: root.eventNote(event.modelData)
            detail: event.modelData.place
            onClicked: root.choose({ "do": "event", id: event.modelData.id, date: event.modelData.date })
        }
        ChoiceButton {
            id: join
            objectName: "panelJoin"
            visible: event.modelData.join
            Layout.leftMargin: Theme.space2
            Layout.rightMargin: Theme.space4
            text: qsTr("Join")
            onClicked: root.choose({ "do": "join", id: event.modelData.id })
        }
    }
}
