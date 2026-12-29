import QtQuick
import QtQuick.Layouts
import Hyperbox
import Hyperbox.Ui

// The address and key of a server the person runs themselves (booking, signature images): the
// address is saved in the settings file and the key in the keyring. Empty by default; the app
// makes no request to it until both are set.
SettingGroup {
    id: root

    property string addressLabel: qsTr("Server address")
    property string addressHint: qsTr("Starts with https://; plain http is only for localhost.")
    property string secretLabel
    property string secretHint: ""
    property string saveLabel: qsTr("Save")
    property string linkText: ""
    property url linkAddress
    property string objectPrefix: "ownServer"
    property string initialAddress: ""
    property bool keySet: false
    property bool busy: false
    property string error: ""
    property string notice: ""
    readonly property string address: addressField.text
    readonly property string secret: secretField.text

    signal saveRequested(string address, string secret)
    signal linkClicked()

    function setAddress(text) {
        if (addressField.text !== text) addressField.text = text
    }
    function clearSecret() { secretField.text = "" }
    function clearMessages() { root.error = ""; root.notice = "" }

    onInitialAddressChanged: setAddress(initialAddress)
    Component.onCompleted: setAddress(initialAddress)

    SettingCard {
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 14
            TextField {
                id: addressField
                objectName: root.objectPrefix + "Address"
                Layout.fillWidth: true
                label: root.addressLabel
                hint: root.addressHint
                placeholderText: "https://"
                input.inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            }
            TextField {
                id: secretField
                objectName: root.objectPrefix + "Secret"
                Layout.fillWidth: true
                label: root.secretLabel
                hint: root.error === "" ? root.secretHint : ""
                error: root.error
                echoMode: TextInput.Password
                input.inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Button {
                    objectName: root.objectPrefix + "Save"
                    variant: "primary"
                    size: "sm"
                    text: root.saveLabel
                    loading: root.busy
                    loadingLabel: root.saveLabel
                    enabled: !root.busy
                    onClicked: {
                        root.error = ""
                        root.notice = ""
                        root.saveRequested(root.address, root.secret)
                    }
                }
                Label {
                    objectName: root.objectPrefix + "Notice"
                    Layout.fillWidth: true
                    visible: text !== ""
                    style: Theme.text.caption
                    color: Theme.fgMuted
                    wrapMode: Text.WordWrap
                    text: root.notice
                }
            }
            Label {
                Layout.fillWidth: true
                visible: root.linkText !== ""
                style: Theme.text.caption
                color: Theme.fgMuted
                wrapMode: Text.WordWrap
                textFormat: Text.StyledText
                linkColor: Theme.accent
                text: "<a href=\"" + root.linkAddress + "\">" + root.linkText + "</a>"
                onLinkActivated: root.linkClicked()
            }
        }
    }
}
