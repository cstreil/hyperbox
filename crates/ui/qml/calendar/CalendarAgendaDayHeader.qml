import QtQuick
import QtQuick.Layouts
import Hyperbox.Ui

// The big day number and its name in the Agenda list (.d>header): Today and Tomorrow by name,
// today in the accent.
ColumnLayout {
    id: header
    objectName: "agendaDayHeader"

    property date day: new Date()
    property date today: new Date()
    readonly property bool current: day.getFullYear() === today.getFullYear()
        && day.getMonth() === today.getMonth() && day.getDate() === today.getDate()
    readonly property date nextDay: new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1, 12)
    readonly property bool tomorrow: day.getFullYear() === nextDay.getFullYear()
        && day.getMonth() === nextDay.getMonth() && day.getDate() === nextDay.getDate()
    readonly property string name: current ? qsTr("Today") : tomorrow ? qsTr("Tomorrow")
        : Format.locale.toString(day, "dddd")
    // .d>header b: font-size 22px, line-height 26px.
    readonly property int numberSize: 22
    readonly property int numberLine: 26

    spacing: 0
    Layout.fillWidth: true
    Layout.minimumWidth: 0

    Label {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: String(header.day.getDate())
        style: Theme.text.title
        font.pixelSize: Theme.px(header.numberSize)
        lineHeight: Theme.px(header.numberLine)
        font.weight: Font.DemiBold
        color: header.current ? Theme.accent : Theme.fg
        maximumLineCount: 1
    }
    Label {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: header.name
        style: Theme.text.caption
        color: header.current ? Theme.accent : Theme.fgSubtle
        elide: Text.ElideRight
        maximumLineCount: 1
    }
}
