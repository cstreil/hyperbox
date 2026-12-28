import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// The agenda's event details pane: every event state the card shows, the pane's fixed answer
// bar, keyboard order from the toolbar to the answer bar, and the calm empty state.
Item {
    id: test
    width: 1280
    height: 800
    readonly property bool busy: driver.busy
    readonly property var pane: paneLoader.item
    property var edits: []
    property var actions: []
    property var keeps: []
    property var uses: []
    property var mores: []
    property string openedUrl: ""
    property real barY: 0

    TestEvent { id: input }
    Loader {
        id: paneLoader
        x: 20
        y: 20
        width: 588
        height: 740
        source: "../../qml/EventDetailsPane.qml"
    }
    Connections {
        target: paneLoader.item
        ignoreUnknownSignals: true
        function onEditRequested(occurrence) { test.edits.push(occurrence) }
        function onActionRequested(action) { test.actions.push(action) }
        function onKeepRequested() { test.keeps.push(true) }
        function onUseProviderRequested() { test.uses.push(true) }
        function onMoreRequested(anchor) { test.mores.push(anchor) }
    }

    function base(extra) {
        return Object.assign({
            key: "e:base", title: "Product sync", calendar: "Team", account: "Fastmail", accountId: 1,
            tone: 4, shade: 1, startMs: new Date(2026, 10, 13, 13, 30).getTime(), endMs: new Date(2026, 10, 13, 14, 30).getTime(),
            startDate: "2026-11-13", endDate: "2026-11-13", allDay: false,
            location: "Room 4", notes: "", guests: [], role: "organizer", response: "", canRespond: false,
            canRemove: true, editable: true, cancelled: false, pending: false
        }, extra)
    }
    function ownEvent() {
        return test.base({ key: "e:own", notes: "Review the launch checklist." })
    }
    function seriesEvent() {
        return test.base({ key: "e:series", title: "Weekly planning", recurringInstance: true, notes: "Every Friday." })
    }
    function guestEvent(extra) {
        return test.base(Object.assign({
            key: "e:guest", title: "Offsite venue visit", role: "guest", editable: false, canRemove: true,
            canRespond: true, response: "unanswered", location: "The print works, Hall 2",
            notes: "Bring the floor plan.",
            guests: [
                { name: "Sara Nabil", email: "sara@example.com", status: "organizer" },
                { name: "Omar Farouk", email: "omar@example.com", status: "accepted" },
                { name: "Karim Mansour", email: "karim@example.com", status: "tentative" },
                { name: "Dalia Noor", email: "dalia@example.com", status: "declined" },
                { name: "You", email: "me@example.com", status: "unanswered" }
            ]
        }, extra ?? {}))
    }
    function meetingEvent() {
        return test.base({
            key: "e:meeting", title: "Design review", role: "viewer", editable: false, canRemove: false,
            canRespond: false, joinUrl: "https://zoom.us/j/123?pwd=example", meetingProvider: "Zoom",
            location: "Room 4"
        })
    }
    function readOnlyEvent() {
        return test.base({
            key: "e:read", title: "Town hall", role: "viewer", editable: false, canRemove: false,
            canRespond: false, location: "Hall 2", guests: []
        })
    }
    function conflictEvent() {
        return test.base({
            key: "e:conflict", title: "Product sync",
            conflict: {
                calendar: "c:1", uid: "uid-3", kind: "deleted", provider: "Google", title: "Product sync",
                head: "Deleted in Google",
                body: "You changed this event here, and it was deleted in Google. Keep mine adds it again.",
                rows: [{ label: "Event", mine: "Changed", theirs: "Deleted", mineNote: "", theirsNote: "", long: false }],
                guests: 2
            }
        })
    }
    function cancelledEvent() {
        return test.base({
            key: "e:cancelled", title: "Cancelled sync", cancelled: true, role: "guest", editable: true,
            canRemove: true, canRespond: true, response: "yes",
            joinUrl: "https://meet.google.com/abc-defg-hij", meetingProvider: "Google Meet",
            guests: [{ name: "Sara Nabil", email: "sara@example.com", status: "organizer" }]
        })
    }
    function bookingEvent() {
        return test.base({
            key: "e:booking", title: "Lena Fischer · Intro call", role: "organizer", editable: false,
            canRemove: true, location: "Room 4",
            guests: [{ name: "Lena Fischer", email: "lena@example.com", status: "accepted" }]
        })
    }
    function bookingObject() {
        return {
            id: "b:1", name: "Lena Fischer", email: "lena@example.com",
            start: new Date(2026, 10, 13, 13, 30).getTime(), end: new Date(2026, 10, 13, 14, 30).getTime(),
            status: "confirmed", createdAt: new Date(2026, 10, 10, 12, 0).getTime(),
            eventTypeId: "intro", eventType: { id: "intro", title: "Intro call", config: { questions: [] } },
            location: { kind: "video", label: "Google Meet" }, answers: {}, timezone: ""
        }
    }
    function longEvent() {
        const lines = []
        for (let i = 1; i <= 28; ++i)
            lines.push("Line " + i + ": bring the floor plan and the seating chart for Hall 2, then check the terrace with the venue team.")
        return test.guestEvent({ key: "e:long", title: "Long notes", notes: lines.join("\n\n") })
    }

    function all(item, predicate, out = []) {
        if (!item) return out
        if (predicate(item)) out.push(item)
        for (const child of item.children) all(child, predicate, out)
        return out
    }
    function named(name) {
        return test.all(test.pane, i => i.objectName === name)[0] ?? null
    }
    function visibleNamed(name) {
        const item = test.named(name)
        return item && item.visible ? item : null
    }
    function visibleText(text) {
        return test.all(test.pane, i => i.visible && i.text === text)[0] ?? null
    }
    function click(item) {
        if (!item?.visible || !item.enabled) throw new Error("cannot click a hidden or disabled item")
        input.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    function key(k, modifiers = Qt.NoModifier) { input.keyClick(k, modifiers, -1) }
    function active() { return paneLoader.Window.window.activeFocusItem }
    function check(ok, message) { if (!ok) throw new Error(message) }

    StepDriver {
        id: driver
        interval: 25
        timeout: 6000
        steps: [
            { what: "the pane loads", until: () => !!test.pane,
              then: () => { test.pane.event = test.ownEvent() } },
            { what: "own event: toolbar, title, time, facts, notes and no answer bar",
              until: () => test.pane.event?.key === "e:own",
              then: () => {
                  const edit = test.visibleNamed("eventEditButton")
                  const remove = test.visibleNamed("eventDeleteButton")
                  const more = test.visibleNamed("eventMoreButton")
                  test.check(edit?.text === "Edit event" && edit.Accessible.name === "Edit event", "edit action")
                  test.check(remove?.text === "Delete event" && remove.Accessible.name === "Delete event", "delete action")
                  test.check(more?.text === "More actions" && more.Accessible.name === "More actions", "more action")
                  const title = test.all(test.pane, i => i.visible && i.text === "Product sync" && i.font?.pixelSize === Theme.px(22))[0]
                  test.check(!!title, "reader title size")
                  const schedule = test.pane.schedule(test.pane.event)
                  test.check(schedule.includes("Friday, November 13") && schedule.includes("1:30") && schedule.includes(" to ") && schedule.includes("2:30"),
                             "time in words: " + schedule)
                  test.check(!!test.visibleText("Room 4") && !!test.visibleText("Team, Fastmail"), "facts")
                  test.check(test.visibleNamed("paneFactsRule") !== null, "facts rule before the notes")
                  test.check(!!test.visibleText("Review the launch checklist."), "notes")
                  test.check(!test.visibleText("0 guests") && !test.visibleText("1 guest"), "no guest heading")
                  test.check(!test.visibleNamed("eventAnswerBar"), "no answer bar for own event")
                  test.click(more)
                  test.check(test.mores.length === 1 && test.mores[0] === more, "more action anchor")
                  test.click(edit)
                  test.check(test.edits.length === 1 && test.edits[0].key === "e:own", "edit signal")
                  test.click(remove)
                  test.check(test.actions.join() === "delete", "delete signal")
                  test.pane.focusFirst(Qt.TabFocusReason)
                  test.check(test.active() === edit, "focusFirst picks the edit action")
                  test.actions = []; test.mores = []; test.edits = []
                  test.pane.event = test.seriesEvent()
              } },
            { what: "the series event shows its occurrence edit label",
              until: () => test.pane.event?.key === "e:series",
              then: () => {
                  const edit = test.visibleNamed("eventEditButton")
                  test.check(edit?.text === "Edit this occurrence" && edit.Accessible.name === "Edit this occurrence", "occurrence edit label")
                  test.click(edit)
                  test.check(test.edits.length === 1 && test.edits[0].recurringInstance === true, "edit occurrence signal")
                  test.edits = []
                  test.pane.event = test.guestEvent()
              } },
            { what: "guest event: the answer bar and guest answers",
              until: () => test.pane.event?.key === "e:guest",
              then: () => {
                  const bar = test.visibleNamed("eventAnswerBar")
                  test.check(!!bar, "answer bar for a guest who can answer")
                  const yes = test.visibleNamed("eventAnsweryes")
                  const maybe = test.visibleNamed("eventAnswermaybe")
                  const no = test.visibleNamed("eventAnswerno")
                  test.check(yes?.text === "Yes" && yes.Accessible.name === "Respond Yes", "yes answer")
                  test.check(maybe?.text === "Maybe" && maybe.Accessible.name === "Respond Maybe", "maybe answer")
                  test.check(no?.text === "No" && no.Accessible.name === "Respond No", "no answer")
                  test.check(!yes.selected && !maybe.selected && !no.selected, "no answer marked at start")
                  for (const [person, answer] of [["Sara Nabil", "Organizer"], ["Omar Farouk", "Yes"], ["Karim Mansour", "Maybe"], ["Dalia Noor", "No"], ["You", "No answer yet"]]) {
                      const status = test.all(test.pane, i => i.visible && i.text === answer && i.Accessible.name === person + " · " + answer)[0]
                      test.check(!!status, "guest answer " + person + " " + answer)
                  }
                  test.check(!!test.visibleText("Offsite venue visit") && !!test.visibleText("The print works, Hall 2"), "guest facts")
                  test.check(!!test.visibleText("Bring the floor plan."), "guest notes")
                  test.check(test.actions.length === 0, "no answer at selection")
                  test.click(maybe)
                  test.check(test.actions.join() === "tentative", "maybe action")
                  test.actions = []
                  test.pane.event = test.guestEvent({ response: "maybe" })
              } },
            { what: "the chosen answer is marked and clicking it sends nothing",
              until: () => test.pane.event?.response === "maybe",
              then: () => {
                  const yes = test.visibleNamed("eventAnsweryes")
                  const maybe = test.visibleNamed("eventAnswermaybe")
                  const no = test.visibleNamed("eventAnswerno")
                  test.check(!yes.selected && maybe.selected && !no.selected, "only may be selected")
                  test.check(maybe.Accessible.checked === true && yes.Accessible.checked === false, "checked accessibility")
                  test.click(maybe)
                  test.check(test.actions.length === 0, "the chosen answer does not send again")
                  test.click(no)
                  test.check(test.actions.join() === "declined", "no action")
                  test.actions = []
                  test.pane.event = test.guestEvent()
              } },
            { what: "the focus chain runs from the toolbar to the answer bar",
              until: () => test.pane.event?.response === "unanswered" && test.visibleNamed("eventDeleteButton"),
              then: () => {
                  test.actions = []
                  const remove = test.visibleNamed("eventDeleteButton")
                  const more = test.visibleNamed("eventMoreButton")
                  const yes = test.visibleNamed("eventAnsweryes")
                  const maybe = test.visibleNamed("eventAnswermaybe")
                  const no = test.visibleNamed("eventAnswerno")
                  for (const button of [remove, more, yes, maybe, no])
                      test.check(button.activeFocusOnTab && (button.focusPolicy & Qt.TabFocus), "button in the focus chain")
                  // macOS leaves buttons out of Tab unless full keyboard access is on; the chain
                  // itself is checked where it includes them.
                  if (!Platform.nativeMenuBar) {
                      test.check(remove.nextItemInFocusChain(true) === more, "delete to More")
                      test.check(more.nextItemInFocusChain(true) === yes, "More to Yes")
                      test.check(yes.nextItemInFocusChain(true) === maybe, "Yes to Maybe")
                      test.check(maybe.nextItemInFocusChain(true) === no, "Maybe to No")
                  }
                  test.check(yes.Accessible.name === "Respond Yes" && maybe.Accessible.name === "Respond Maybe"
                             && no.Accessible.name === "Respond No", "accessible answer names")
                  test.pane.focusFirst(Qt.TabFocusReason)
                  test.check(test.active() === remove, "focusFirst lands on the first toolbar action")
                  test.actions = []
                  yes.forceActiveFocus(Qt.TabFocusReason)
                  maybe.forceActiveFocus(Qt.TabFocusReason)
                  no.forceActiveFocus(Qt.TabFocusReason)
                  test.check(test.actions.length === 0, "focus sends no answer")
                  test.key(Qt.Key_Space)
                  test.check(test.actions.join() === "declined", "Space on No sends the answer")
                  test.check(no.Accessible.checked === false, "the selection waits for the event update")
                  test.actions = []
                  test.pane.event = test.meetingEvent()
              } },
            { what: "meeting: join fallback and Meet failure note",
              until: () => test.pane.event?.key === "e:meeting" && !!test.visibleText("Join Zoom"),
              then: () => {
                  test.pane.openMeeting = url => { test.openedUrl = url; return false }
                  test.click(test.visibleText("Join Zoom"))
                  test.check(test.openedUrl === "https://zoom.us/j/123?pwd=example" && test.pane.joinFailed, "join uses the URL and reports failure")
                  test.check(!!test.visibleText("Could not open the meeting."), "join failure text")
                  test.click(test.visibleText("Copy link"))
                  test.check(test.pane.linkCopied && !!test.visibleText("Meeting link copied."), "copy link recovery")
                  test.pane.event = test.base({ key: "e:meetfail", title: "Meet failure", meetFailed: true, meetPending: true })
              } },
            { what: "pending and failed Meet show as in the card",
              until: () => test.pane.event?.key === "e:meetfail",
              then: () => {
                  test.check(!!test.visibleText("Google could not create the Meet link."), "Meet failure")
                  test.check(!!test.visibleText("Creating Google Meet link…"), "Meet pending")
                  test.pane.event = test.conflictEvent()
              } },
            { what: "conflict: what differs and the choices",
              until: () => test.pane.event?.key === "e:conflict",
              then: () => {
                  const inset = test.visibleNamed("conflictInset")
                  test.check(!!inset && test.pane.conflict?.head === "Deleted in Google", "conflict inset")
                  test.check(!!test.visibleText("Deleted in Google") && !!test.visibleText("Changed") && !!test.visibleText("Deleted"), "conflict rows")
                  const keep = test.visibleNamed("conflictKeep")
                  const theirs = test.visibleNamed("conflictTheirs")
                  test.check(keep?.text === "Keep mine" && theirs?.text === "Use Google’s", "conflict buttons")
                  test.click(keep)
                  test.check(test.pane.askGuests && !!test.visibleText("Send to 2 guests?") && keep.text === "Send", "asks before inviting guests again")
                  test.check(test.keeps.length === 0, "nothing sent before the answer")
                  test.click(keep)
                  test.check(test.pane.choosing === "keep" && test.keeps.length === 1, "Keep mine requested")
                  test.pane.choosing = ""
                  test.pane.refused = "Google refused your version."
                  test.check(!!test.all(test.pane, i => i.visible && i.text?.startsWith("Google refused your version."))[0], "refusal text")
                  test.click(theirs)
                  test.check(test.pane.choosing === "theirs" && test.uses.length === 1, "Use theirs requested")
                  test.pane.event = test.cancelledEvent()
              } },
            { what: "cancelled event",
              until: () => test.pane.event?.key === "e:cancelled",
              then: () => {
                  test.check(test.pane.choosing === "" && test.pane.refused === "" && !test.pane.askGuests, "state resets for another event")
                  const title = test.all(test.pane, i => i.visible && i.text === "Cancelled sync")[0]
                  test.check(title?.font.strikeout === true, "struck title")
                  test.check(!!test.visibleText("Cancelled"), "cancelled label")
                  test.check(!test.visibleText("Join Google Meet"), "no meeting for a cancelled event")
                  test.check(!test.visibleNamed("eventAnswerBar"), "no answer bar for a cancelled event")
                  test.check(!test.visibleNamed("eventDeleteButton"), "no delete for a cancelled event")
                  test.check(!!test.visibleNamed("eventEditButton"), "edit stays for an editable cancelled event")
                  test.pane.event = test.readOnlyEvent()
              } },
            { what: "read-only calendar",
              until: () => test.pane.event?.key === "e:read",
              then: () => {
                  test.check(!test.visibleNamed("eventEditButton") && !test.visibleNamed("eventDeleteButton"), "no edit or delete")
                  test.check(test.visibleNamed("paneFactsRule") === null, "no facts rule without guests or notes")
                  const more = test.visibleNamed("eventMoreButton")
                  test.check(!!more && more.Accessible.name === "More actions", "more stays")
                  test.check(!test.visibleNamed("eventAnswerBar"), "no answer bar")
                  test.check(!test.visibleText("Your response"), "no response row for a viewer")
                  test.click(more)
                  test.check(test.mores.length === 1 && test.mores[0] === more, "more emits its anchor")
                  test.pane.focusFirst(Qt.TabFocusReason)
                  test.check(test.active() === more, "focusFirst skips hidden actions")
                  test.mores = []
                  test.pane.event = test.guestEvent({ key: "e:readguest", editable: false, canRemove: false, canRespond: false, response: "yes" })
              } },
            { what: "read-only guest keeps the response mark",
              until: () => test.pane.event?.key === "e:readguest",
              then: () => {
                  test.check(!test.visibleNamed("eventAnswerBar"), "no answer bar without canRespond")
                  test.check(!!test.visibleText("Your response"), "response row")
                  const mark = test.all(test.pane, i => i.person === "Your response" && i.info !== undefined)[0]
                  test.check(mark?.visible && mark.info[1] === "Accepted", "response mark")
                  test.pane.event = test.guestEvent({ key: "e:invite", notes: "Agenda", invitationDetails: "Agenda\nPasscode: 4567" })
              } },
            { what: "invitation details disclosure",
              until: () => test.pane.event?.key === "e:invite",
              then: () => {
                  const toggle = test.visibleNamed("calendarInvitationToggle")
                  test.check(!!toggle, "invitation toggle")
                  test.click(toggle)
              } },
            { what: "the invitation details show",
              until: () => test.pane.invitationExpanded,
              then: () => {
                  test.check(!!test.all(test.pane, i => i.visible && i.text?.includes("Passcode: 4567"))[0], "passcode")
                  test.click(test.visibleNamed("calendarInvitationToggle"))
              } },
            { what: "the invitation details hide",
              until: () => !test.pane.invitationExpanded,
              then: () => { test.pane.event = test.bookingEvent() } },
            { what: "booking: the booking section replaces location and guests",
              until: () => test.pane.event?.key === "e:booking",
              then: () => {
                  test.pane.bookingFor = event => event?.key === "e:booking" ? test.bookingObject() : null
              } },
            { what: "the booking shows",
              until: () => test.pane.booking?.id === "b:1",
              then: () => {
                  test.check(!!test.visibleNamed("bookingInset"), "booking inset")
                  const via = test.visibleNamed("bookingVia")
                  test.check(via?.text.startsWith(qsTr("Booked from your link")), "booking line: " + via?.text)
                  test.check(!test.visibleNamed("eventAnswerBar"), "no answer bar for a booking")
                  test.check(!test.visibleText("Room 4"), "location hidden with a booking")
                  test.check(!test.visibleText("1 guest"), "guest list hidden with a booking")
                  test.pane.bookingFor = event => null
                  test.pane.event = test.longEvent()
              } },
            { what: "long notes scroll between the toolbar and the answer bar",
              until: () => test.pane.event?.key === "e:long" && !!test.visibleNamed("eventAnswerBar"),
              then: () => {
                  const scroll = test.visibleNamed("eventDetailsScroll")
                  const bar = test.visibleNamed("eventAnswerBar")
                  const toolbar = scroll.mapToItem(test.pane, 0, 0)
                  const barTop = bar.mapToItem(test.pane, 0, 0).y
                  test.check(!!scroll && !!bar, "scroll and answer bar")
                  test.check(scroll.contentHeight > scroll.height, "the content is taller than the viewport")
                  test.check(toolbar.y + scroll.height <= barTop + 1, "the scroll area ends above the answer bar")
                  test.check(bar.mapToItem(test.pane, 0, 0).y + bar.height <= test.pane.height - 15, "the answer bar rests at the bottom")
                  test.barY = bar.mapToItem(test.pane, 0, 0).y
                  scroll.contentY = scroll.contentHeight
              } },
            { what: "the answer bar stays fixed while the notes scroll",
              then: () => {
                  const scroll = test.visibleNamed("eventDetailsScroll")
                  const bar = test.visibleNamed("eventAnswerBar")
                  test.check(scroll.contentY > 0, "the notes scrolled")
                  test.check(Math.abs(bar.mapToItem(test.pane, 0, 0).y - test.barY) <= 1, "answer bar fixed")
                  test.pane.event = null
              } },
            { what: "no event: a calm empty state",
              until: () => test.pane.event === null,
              then: () => {
                  test.check(test.visibleNamed("eventDetailsEmpty") !== null, "empty state visible")
                  test.check(!!test.visibleText("Select an event to see its details"), "empty state text")
                  test.check(!test.visibleNamed("eventDetailsScroll") && !test.visibleNamed("eventAnswerBar"), "no content or answer bar")
                  test.check(!test.visibleNamed("eventEditButton") && !test.visibleNamed("eventDeleteButton") && !test.visibleNamed("eventMoreButton"), "no toolbar")
                  test.pane.focusFirst(Qt.TabFocusReason)
                  test.check(test.actions.length === 0, "no action with no event")
              } }
        ]
    }
}
