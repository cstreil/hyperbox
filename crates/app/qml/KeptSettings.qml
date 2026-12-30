import QtCore
import QtQml
import Hyperbox

// QtCore's Settings, for every one that declares properties. Qt 6.12 loads the properties in their
// order. At a key that the file does not have yet (a new version brought it), it takes the values
// of all properties to write them, also of those it has not loaded: these are still the defaults,
// and half a second later they replace what the person chose (docs/agents/qml.md).
//     KeptSettings { location: AppInfo.settingsFile; category: "reading"; property string markRead: "open" }
Settings {
    id: root
    Component.onCompleted: AppInfo.keepSettings(root)
}
