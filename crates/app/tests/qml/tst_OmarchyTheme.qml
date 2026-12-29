// env: HYPERBOX_OMARCHY_STATE=crates/app/tests/fixtures/omarchy
import QtCore
import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"
import "../../../ui/tests/support/reveal.js" as Scroll

// Run by crates/app/tests/qml.rs. In an Omarchy session (docs/adr/fork-0002) the app shows the
// colors of Omarchy's theme, whatever mode and theme are stored; Settings › Appearance and the
// palette offer no mode and no theme until "Use a different theme" is on, and the stored choice is
// back then.
Item {
    id: test
    readonly property bool busy: driver.busy
    readonly property var main: mainWindow.item
    readonly property Item stage: main ? main.contentItem.children[0] : null
    readonly property var settings: stage?.children.find(c => c.item && c.item.removeDialog)?.item ?? null
    readonly property var pages: settings?.pages ?? null

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function findBy(item, test) {
        for (const c of item?.children ?? []) {
            if (!c.visible) continue
            if (test(c)) return c
            const found = findBy(c, test)
            if (found) return found
        }
        return null
    }
    function named(name) { return findBy(settings, c => c.objectName === name) }
    function themeGrid() { return findBy(settings, c => c.addButton !== undefined && c.cardMenu !== undefined) }
    function modes() {
        const commands = [...main.data].find(c => c.followsDesktop !== undefined && c.sources !== undefined)
        return [].concat(...commands.sources[1].groups().map(g => g.items)).filter(i => i.id.startsWith("mode:")).length
    }
    // A stored color has four decimals: one step of 255 is the same color.
    function near(a, b) {
        const want = Qt.color(b)
        return ["r", "g", "b"].every(k => Math.abs(a[k] - want[k]) < 1.5 / 255)
    }
    function click(item) {
        check(item !== null, "a control to click")
        if (!item) return
        Scroll.reveal(item)
        events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    TestEvent { id: events }

    Settings { id: saved; location: AppInfo.settingsFile }
    Loader { id: mainWindow; active: false; source: "qrc:/qt/qml/Hyperbox/qml/Main.qml" }
    Component.onCompleted: {
        saved.setValue("appearance/mode", "light")
        saved.setValue("appearance/theme", "stock:everforest")
        saved.sync()
        mainWindow.active = true
    }

    StepDriver {
        id: driver
        windows: [test.main]
        timeout: 12000
        // Omarchy is a Linux: elsewhere there is no session to find.
        steps: Qt.platform.os !== "linux" ? [] : [
            { what: "the app shows Omarchy's colors, not the stored theme",
              until: () => !!test.main && test.main.visible && test.main.mailOpen && Theme.current === "system-dark" && test.near(Theme.canvas, "#1e1e2e"),
              then: () => {
                  test.check(test.near(Theme.fg, "#cdd6f4"), "the text color, got " + Theme.fg)
                  test.check(test.near(Theme.accentSolid, "#89b4fa"), "the accent, got " + Theme.accentSolid)
                  test.check(test.modes() === 0, "the palette offers no mode")
                  test.main.openSettingsSection("Appearance")
              } },
            { what: "Appearance names the Omarchy theme", until: () => test.pages?.section === "Appearance" && test.named("omarchyThemeRow") !== null,
              then: () => {
                  test.check(test.named("omarchyThemeRow").description.includes("Catppuccin"), "the theme's name, got " + test.named("omarchyThemeRow").description)
                  test.check(!test.pages.themeControl.visible, "no mode to choose")
                  test.check(test.themeGrid() === null, "no theme to choose")
                  test.check(!test.named("ownThemeSwitch").checked, "the switch is off by default")
                  test.click(test.named("ownThemeSwitch"))
              } },
            { what: "the switch brings the stored choice back", until: () => test.themeGrid() !== null && Theme.current === "system-light"
                      && Themes.listJson !== "" && Qt.colorEqual(Theme.canvas, JSON.parse(Themes.listJson).find(e => e.id === "stock:everforest").light.palette.canvas),
              then: () => {
                  test.check(test.pages.themeControl.visible, "the mode shows")
                  test.check(test.pages.themeControl.value === "light", "with the stored mode")
                  test.check(test.named("omarchyThemeRow") === null, "the note goes")
                  test.check(test.modes() === 3, "the palette offers the modes")
                  test.click(test.named("ownThemeSwitch"))
              } },
            { what: "off again: Omarchy's colors, and the choice stays stored", until: () => test.themeGrid() === null && Theme.current === "system-dark" && test.near(Theme.canvas, "#1e1e2e"),
              then: () => test.check(test.settings.appearance.theme === "stock:everforest" && test.settings.appearance.mode === "light", "the stored choice") }
        ]
    }
}
