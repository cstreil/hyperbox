import QtQuick
import QtQuick.Layouts
import Hyperbox
import Hyperbox.Ui

// Settings › Booking while booking is off (Hyperbox Screens, page Settings: SettingsLayout, Booking
// off): one action ("Set up booking", or "Continue setup" when a setup is saved on this computer),
// and what the booking service keeps.
SettingsPage {
    id: root
    objectName: "bookingOff"
    // A setup is saved on this computer: { slug, calendars, step } (the snapshot's `setup`).
    property var saved: null
    property bool busy: false
    readonly property bool serverKeySet: BookingKit.snapshot.signupKeySet ?? false
    signal startClicked()
    signal resumeClicked()
    signal startOverClicked()

    title: qsTr("Booking")
    lede: qsTr("People use your link to book a time when you are free.")

    BookingCall {
        id: saveServerCall
        onDone: {
            serverFields.busy = false
            serverFields.notice = qsTr("Server saved.")
            serverFields.clearSecret()
        }
        onFailed: (text, field, code) => {
            if (code === "cancelled") return
            serverFields.busy = false
            serverFields.error = text
        }
    }

    function resumeText() {
        const s = root.saved
        if (!s) return ""
        const link = "<span style='font-weight:500'>" + BookingKit.base + s.slug + "</span>"
        const count = (s.calendars ?? []).filter(c => c.checkBusy).length
        const calendars = count === 1 ? qsTr("1 calendar") : qsTr("%n calendars", "", count)
        if (s.step > 1)
            return (s.step ?? 1) === 2
                ? qsTr("Saved: your link %1 and %2. Next: your calendars.").arg(link).arg(calendars)
                : qsTr("Saved: your link %1 and %2. Next: your hours.").arg(link).arg(calendars)
        return qsTr("Saved: your link %1. Next: your link.").arg(link)
    }

    SettingGroup {
        title: qsTr("Your link")
        SettingCard {
            // Without a server of one's own the app makes no booking request: the page says
            // what is needed, and the fields below take the address and its sign-up key.
            SettingRow {
                objectName: "bookingNeedsServer"
                visible: !BookingKit.configured
                title: qsTr("Your own server is needed")
                description: qsTr("Booking needs your own booking server. Set it up as described in services/booking/README.md, then enter its address and sign-up key here.")
                details: Button {
                    objectName: "bookingServerGuide"
                    variant: "ghost"
                    size: "sm"
                    trailingIcon: "external"
                    text: "services/booking/README.md"
                    onClicked: Qt.openUrlExternally("https://github.com/cstreil/hyprpost/blob/main/services/booking/README.md")
                }
            }
            SettingRow {
                visible: BookingKit.configured && !root.saved
                title: qsTr("Booking is off")
                description: qsTr("Share one link. People pick a free time, and it goes into your calendar.")
                Button {
                    objectName: "bookingSetUp"
                    variant: "primary"
                    text: qsTr("Set up booking")
                    loading: root.busy
                    loadingLabel: qsTr("Set up booking")
                    onClicked: root.startClicked()
                }
            }
            // A setup is saved on this computer.
            SettingRow {
                objectName: "bookingResume"
                visible: BookingKit.configured && !!root.saved
                title: qsTr("Continue where you stopped")
                description: root.resumeText()
                Button {
                    objectName: "bookingStartOver"
                    variant: "ghost"
                    text: qsTr("Start over")
                    onClicked: root.startOverClicked()
                }
                Button {
                    objectName: "bookingContinueSetup"
                    variant: "primary"
                    text: qsTr("Continue setup")
                    onClicked: root.resumeClicked()
                }
            }
        }
    }


    ServerFields {
        id: serverFields
        objectPrefix: "bookingServer"
        title: qsTr("Your booking server")
        subtitle: qsTr("The server that holds your booking page and the copy of your calendar access.")
        addressLabel: qsTr("Server address")
        addressHint: qsTr("Starts with https://; plain http is only for localhost.")
        secretLabel: qsTr("Sign-up key")
        secretHint: root.serverKeySet
            ? qsTr("A key is saved in your keyring. Leave it empty to keep it.")
            : qsTr("The server's SIGNUP_KEY. It is kept in your keyring.")
        initialAddress: BookingKit.snapshot.server ?? ""
        keySet: root.serverKeySet
        onSaveRequested: (address, secret) => {
            serverFields.busy = true
            serverFields.error = ""
            serverFields.notice = ""
            saveServerCall.run("saveServer", { server: address, signupKey: secret })
        }
    }

    SettingGroup {
        title: qsTr("What the booking service keeps")
        SettingCard {
            Repeater {
                model: [
                    { icon: "cloud-upload", title: qsTr("A copy of your calendar access"), body: qsTr("Only for the calendars you pick, so your link works while this computer is off.") },
                    { icon: "eye", title: qsTr("Busy times, not events"), body: qsTr("Your page never shows your events.") },
                    { icon: "lock", title: qsTr("Encrypted passwords"), body: qsTr("The key is in your link. Without it, the service cannot read them.") },
                    { icon: "trash", title: qsTr("Removed when you turn it off"), body: qsTr("Your link stops working, and the service deletes the copy.") }
                ]
                delegate: SettingRow {
                    id: fact
                    required property var modelData
                    title: modelData.title
                    description: modelData.body
                    leading: Icon {
                        anchors.centerIn: parent
                        name: fact.modelData.icon
                        size: 15
                        color: Theme.fgMuted
                    }
                }
            }
        }
    }
}
