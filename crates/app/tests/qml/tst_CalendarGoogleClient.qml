import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// The calendar for a Gmail account added with an app password. With no usable Google client (none
// built in, none in the environment, no own client file saved) Connect opens the existing "Use
// your own Google app" page for that account, and Back closes it without starting a sign-in.
// After the own client file is saved, the calendar starts the consent and the account continues
// with the browser sign-in. With a usable client (an own client saved, or a built-in client, as
// the backend reports it) Connect starts the browser sign-in directly. Other providers keep their
// connection path. All on a fake calendar model: no browser, keyring or network.
Item {
    id: test
    readonly property bool busy: driver.busy
    readonly property var calendar: find(main.contentItem, i => i.objectName === "calendarLoader")?.item ?? null
    readonly property var flow: main.contentItem.children[0].children.find(c => c.item?.otherButton)?.item ?? null

    Main { id: main }
    TestEvent { id: events }

    QtObject {
        id: fake
        property string initialDate: "2026-11-30"
        property bool onlineMode: true
        property bool loading: false
        property string error: ""
        property string weekJson: "{}"
        // What the backend knows about the Google client: none, the person's own saved file, or
        // the client built into the build. Both of the latter are a usable client.
        property string clientState: "none"
        property var consents: []
        signal calendarStatus(string key, string state, string message)
        signal openConsent(string url)
        signal refreshFinished(string key, string start, string state, string message, real retryAfterSeconds)
        function loadWeek(start, scope, hidden) {
            weekJson = JSON.stringify({ startDate: start, events: [], accounts: [
                { key: "a:1", name: "Gmail", address: "you@example.com", tone: 1, provider: "Google",
                  service: "Google", google: true, googleClient: clientState !== "none", caldav: false,
                  connected: false, calendarless: false, calendars: [] }] })
        }
        function loadMonth(start, scope, hidden) { loadWeek(start, scope, hidden) }
        function connectCalendar(key) {
            consents = consents.concat([key])
            calendarStatus(key, "authorizing", "")
        }
        function cancelConsent() { calendarStatus("a:1", "cancelled", "") }
        function refreshWeek(start, key) {}
    }

    function check(ok, what) {
        if (!ok) driver.fail(what)
    }
    function click(item) {
        check(item && item.visible && item.enabled && item.width > 0 && item.height > 0, "clickable: " + (item ? item.text : "null"))
        if (item) events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    function find(item, match) {
        if (!item || !item.visible) return null
        if (match(item)) return item
        for (const child of item.children ?? []) {
            const hit = find(child, match)
            if (hit) return hit
        }
        return null
    }
    function named(name) { return find(calendar, i => i.objectName === name) }
    function title() { return named("calendarSetupTitle")?.text ?? "" }
    function body() { return named("calendarSetupTitle")?.parent.bodyItem.text ?? "" }
    function openFlow() { return flow && flow.settled ? flow : null }

    StepDriver {
        id: driver
        windows: [main]
        interval: 35
        timeout: 4000
        steps: [
            { what: "the demo window opens its calendar", until: () => main.visible && !AccountSetup.needed,
              then: () => {
                  Theme.motionScale = 0
                  main.calendarOpen = true
              } },
            { what: "the calendar page loads", until: () => main.displayingCalendar && !!calendar,
              then: () => {
                  calendar.demoMode = false
                  calendar.weekModel = fake
                  calendar.reload()
              } },
            { what: "no Google client: the calm line, Connect is offered",
              until: () => title() === "Add your Google calendar",
              then: () => {
                  check(body() === "A Google calendar needs your own Google app. Select Connect Google Calendar to set it up.",
                        "the calm line, got " + body())
                  check(!main.adding, "no add-account flow yet")
                  click(named("connectGoogleCalendar"))
              } },
            { what: "Connect opens the own Google app page, not the browser",
              until: () => main.adding && openFlow() && flow.step === "ownApp",
              then: () => {
                  check(flow.sceneTitle.text === "Use your own Google app", "the own-app page, got " + flow.sceneTitle.text)
                  check(flow.shownWords[1] === "Google sign-in in the browser is not part of this fork. Use your own Google app to connect the calendar.",
                        "the own-app line, got " + flow.shownWords[1])
                  check(flow.calendarClientOnly && flow.calendarStartAccount?.id === 1, "the calendar account")
                  check(fake.consents.length === 0, "no browser sign-in started")
                  click(flow.backButton)
              } },
            { what: "Back closes it without a sign-in",
              until: () => !main.adding && !flow && title() === "Add your Google calendar" },
            { what: "Connect again opens the own app page",
              until: () => title() === "Add your Google calendar",
              then: () => click(named("connectGoogleCalendar")) },
            { what: "the own client file is saved: the calendar starts the consent",
              until: () => main.adding && openFlow() && flow.step === "ownApp",
              then: () => {
                  fake.clientState = "own"
                  flow.busy = "client"
                  AccountSetup.googleClientSaved(JSON.stringify({ ok: true, file: "client_secret_test.json", project: "hyperbox-test" }))
              } },
            { what: "the consent starts, the calendar page waits",
              until: () => !main.adding && fake.consents.join() === "a:1" && title() === "Continue in your browser",
              then: () => {
                  check(calendar.authorizing === "a:1", "the calendar waits for Google")
                  fake.calendarStatus("a:1", "cancelled", "")
              } },
            { what: "after the saved client, the account uses the browser sign-in",
              until: () => calendar.authorizing === "" && title() === "Add your Google calendar",
              then: () => {
                  check(body() === "See and manage your events next to your mail, and let people book time with you.",
                        "the standard line with a usable client, got " + body())
                  click(named("connectGoogleCalendar"))
              } },
            { what: "the browser sign-in starts directly", until: () => fake.consents.join() === "a:1,a:1" && !main.adding,
              then: () => fake.calendarStatus("a:1", "cancelled", "") },
            { what: "a built-in client: the browser sign-in starts directly too",
              until: () => calendar.authorizing === "" && title() === "Add your Google calendar",
              then: () => {
                  fake.clientState = "builtin"
                  calendar.reload()
              } },
            { what: "the built-in client account", until: () => title() === "Add your Google calendar" && body().startsWith("See and manage"),
              then: () => click(named("connectGoogleCalendar")) },
            { what: "Connect starts the browser sign-in, not the own app page",
              until: () => fake.consents.join() === "a:1,a:1,a:1" && !main.adding }
        ]
    }
}
