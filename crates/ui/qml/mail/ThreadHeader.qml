import QtQuick
import QtQuick.Layouts
import Hyperbox.Ui

// The subject of an open thread, its account and its folders, as one quiet line.
// ThreadHeader { subject: "Flight change for Friday"; tone: 1; account: "Gmail"; address: "…"; folders: ["Inbox", "Travel"] }
// `starred`: a filled star after the subject, on its first line. `noReply`: a "No reply yet"
// badge in warning leads the meta line (a "Remind me if no reply" reminder brought it back).
ColumnLayout {
    id: root

    property string subject
    property int tone: 1
    // The account's icon (path data), first letter, or avatar: its mark before its name.
    property string accountIconPath
    property string accountLetter
    property url accountAvatar
    property string account
    property string address
    property var folders: []
    // The list the thread is read in: the account shows only while the list spans several
    // accounts (Unified Inbox), and the folder that list shows is not repeated in the quiet line.
    property bool showAccount: true
    property string currentFolder: ""
    readonly property var otherFolders: root.folders.filter(folder =>
        String(folder).toLowerCase() !== root.currentFolder.toLowerCase())
    property bool starred: false
    property bool noReply: false
    // The subject line: ReaderPane shows the subject in its toolbar once this has scrolled away.
    readonly property alias title: subjectLine
    // Reading keys (Space, PageDown, arrows…) bubble to the reader pane while the subject has focus.
    signal readingKey(var event)

    onSubjectChanged: subjectLine.deselect()

    // .page h2: 22px/28px, 600, letter-spacing -0.015em. The line height is Theme.text.title's
    // 28 px; no token has a 22 px title size yet, so this style derives it from the token's family.
    readonly property QtObject titleStyle: Theme.TextStyle {
        font: Qt.font({ family: Theme.text.title.font.family, pixelSize: Theme.px(22), weight: 600,
                        letterSpacing: Theme.px(22) * -0.015 })
        lineHeight: Theme.text.title.lineHeight
    }

    // .hb-threadhead: gap 8px; margin-bottom 14px (the parent's spacing comes on top).
    spacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        TextEdit {
            id: subjectLine
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.maximumWidth: Math.ceil(Math.max(subjectMetrics.advanceWidth, subjectMetrics.boundingRect.width)) + 1
            // A TextEdit has no line height: add the title style's CSS half-leading as vertical
            // padding so the first line sits where Label put it and aligns with the star.
            readonly property int halfLeading: Math.max(0, Math.floor((root.titleStyle.lineHeight - Math.round(titleFont.ascent) - Math.round(titleFont.descent)) / 2))
            topPadding: halfLeading
            bottomPadding: Math.max(0, root.titleStyle.lineHeight - Math.round(titleFont.ascent) - Math.round(titleFont.descent) - halfLeading)
            leftPadding: 0
            rightPadding: 0
            readOnly: true
            selectByMouse: true
            cursorVisible: false
            activeFocusOnTab: false
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            renderType: TextEdit.NativeRendering
            font.family: root.titleStyle.font.family
            font.pixelSize: root.titleStyle.font.pixelSize
            font.weight: root.titleStyle.font.weight
            font.letterSpacing: root.titleStyle.font.letterSpacing
            color: Theme.fg
            selectionColor: Theme.highlight
            selectedTextColor: Theme.fg
            text: root.subject
            Accessible.role: Accessible.Heading
            Accessible.readOnly: true
            Accessible.name: root.subject
            Keys.onPressed: event => root.readingKey(event)

            HoverHandler { cursorShape: Qt.IBeamCursor }
            FontMetrics { id: titleFont; font: subjectLine.font }
            TextMetrics { id: subjectMetrics; font: subjectLine.font; text: root.subject }
        }
        Icon {
            objectName: "headerStar"
            visible: root.starred
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: (root.titleStyle.lineHeight - size) / 2
            name: "star-fill"
            size: 16
        }
        Item { Layout.fillWidth: true }
    }
    // .hb-threadhead__meta: one quiet line in fg-subtle. The account (when shown) and the folder
    // names are plain text; folders that do not fit go on to a next line, never out of the reader.
    Flow {
        Layout.fillWidth: true
        // 22 px from the quiet line to the first message / fold (the mockup's .past margin).
        Layout.bottomMargin: 22
        spacing: 8
        Badge {
            objectName: "noReplyBadge"
            visible: root.noReply
            tone: "warning"
            icon: "bell"
            text: qsTr("No reply yet")
        }
        // The account's mark, name and address, quiet; it keeps its accessible name.
        Row {
            id: account
            visible: root.showAccount && (root.account !== "" || root.address !== "")
            spacing: 6
            Accessible.role: Accessible.StaticText
            Accessible.name: root.address !== "" ? root.account + ", " + root.address : root.account
            AccountMark {
                anchors.verticalCenter: parent.verticalCenter
                tone: root.tone
                glyph: root.accountIconPath !== "" || root.accountLetter !== ""
                iconPath: root.accountIconPath
                letter: root.accountLetter
                avatar: root.accountAvatar
                size: root.accountAvatar.toString().length > 0 ? 15 : 12
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                style: Theme.text.caption
                color: Theme.fgSubtle
                text: root.account
            }
            Label {
                visible: root.address !== ""
                anchors.verticalCenter: parent.verticalCenter
                style: Theme.text.caption
                color: Theme.fgSubtle
                text: root.address
            }
        }
        Repeater {
            id: folders
            model: root.otherFolders
            delegate: Label {
                required property string modelData
                style: Theme.text.caption
                color: Theme.fgSubtle
                text: modelData
            }
        }
    }
}
