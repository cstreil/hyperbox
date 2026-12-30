import QtQuick
import QtQuick.Window
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// The panel under the menu bar item on the real app in the demo (docs/adr/fork-0005). It needs the
// real menu bar, so it runs on macOS in the GUI session, in an app bundle, as DockModes.qml:
//     … --args file://$PWD/crates/app/tests/capture/MenuBarPanelApp.qml out.png 400 300
// macOS shows the item of an ad hoc signed app only on its first start (System Settings › Menu Bar
// turns it off after that), so make the bundle with a new file name and `--dev` name for each run.
// Each phase prints "PANEL <phase>", with the panel's place, and holds for `--hold=` ms, for a
// look from outside (`lsappinfo front`: the app in front stays in front). It saves the panel to
// out.png, in dark and as out.png-light.png. "PANEL quit" is the last line.
Item {
    id: test
    width: 400; height: 300
    readonly property bool busy: true
    readonly property int timeout: 240000
    readonly property int hold: Number(Qt.application.arguments.find(a => a.startsWith("--hold="))?.slice(7) ?? 4000)

    Component.onCompleted: Qt.callLater(() => Window.window.hide())
    Loader {
        id: loader
        sourceComponent: Main { width: 1280; height: 820 }
    }
    readonly property var main: loader.item

    property real since: 0
    function held() {
        if (!since) since = Date.now()
        if (Date.now() - since < hold) return false
        since = 0
        return true
    }
    readonly property string out: Qt.application.arguments.find(a => a.endsWith(".png")) ?? ""
    function save(path) { main.trayPanelWindow.contentItem.grabToImage(result => result.saveToFile(path)) }
    function phase(name) {
        const w = main.trayPanelWindow
        console.log("PANEL " + name + " main=" + main.visible + " panel=" + (w?.visible ?? false) + " active=" + (w?.active ?? false)
            + " " + [w?.x, w?.y, w?.width, w?.height].join(",") + " fresh=" + main.trayFresh)
    }

    StepDriver {
        id: driver
        windows: test.main ? [test.main] : []
        timeout: 60000
        steps: [
            { what: "the app is up", until: () => !!test.main && test.main.visible && test.main.mailOpen && OmarchyBar.line !== "",
              then: () => test.phase("up") },
            { what: "the dot", until: () => test.held(), then: () => { test.main.close(); test.main.openTrayPanel(); } },
            { what: "open, no main window", until: () => test.held(), then: () => { test.phase("open"); Theme.current = "dark"; test.save(test.out) } },
            { what: "in light", until: () => test.held(), then: () => { Theme.current = "light"; test.save(test.out + "-light.png") } },
            { what: "shot", until: () => test.held(), then: () => { test.main.trayPanelWindow.hide(); test.phase("closed"); test.main.openTrayPanel() } },
            { what: "open again", until: () => test.held(), then: () => { test.phase("again"); test.main.bringToFront() } },
            { what: "the main window took the focus", until: () => test.held(), then: () => { test.phase("front"); console.log("PANEL quit"); test.main.requestQuit() } }
        ]
    }
}
