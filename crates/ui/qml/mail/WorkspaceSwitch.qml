import QtQuick
import QtQuick.Layouts
import Hyperbox.Ui

// The Mail | Calendar switch under the account switcher of a standalone sidebar. It shows the
// workspace really on screen or pending, as the rail does, and asks for the other one; a refused or
// pending change leaves the thumb where the owner's data says.
//     WorkspaceSwitch { calendar: false; onMailRequested: …; onCalendarRequested: … }
Segmented {
    id: root
    objectName: "workspaceSwitch"

    property bool calendar: false
    property int islandGap: 0
    signal mailRequested(int reason)
    signal calendarRequested(int reason)

    Layout.fillWidth: true
    Layout.leftMargin: 10
    Layout.rightMargin: 10 + islandGap
    Layout.bottomMargin: 4
    label: qsTr("Workspace")
    controlled: true
    reselect: true
    // 6 px side padding keeps both options whole at the narrowest sidebar (208 px), also on islands.
    options: [
        { value: "mail", label: qsTr("Mail"), icon: "mail", padding: 6, objectName: "workspaceMail" },
        { value: "calendar", label: qsTr("Calendar"), icon: "calendar", padding: 6, objectName: "workspaceCalendar" }
    ]
    value: root.calendar ? "calendar" : "mail"
    onActivated: value => {
        const reason = root.activationReason
        // Clicking the calendar option while Calendar shows cancels a pending leave; clicking the
        // mail option while Mail shows does nothing.
        if (value === "mail") {
            if (root.calendar) root.mailRequested(reason)
        } else root.calendarRequested(reason)
    }
}
