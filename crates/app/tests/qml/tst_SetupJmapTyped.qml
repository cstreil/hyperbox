import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. A JMAP server that discovery does not find, typed in the server
// form, on the real AccountSetup in the demo service (no network): the test sends its answers.
// The check gets the typed server alone, a problem shows at its field, the save makes a JMAP
// account, and a switch back to IMAP leaves no JMAP in the request.
Item {
    id: test
    width: 1280
    height: 800
    readonly property bool busy: driver.busy
    readonly property string session: "https://mail.self.example/jmap/session"
    readonly property var settings: ({
        imap: { host: "imap.self.example", port: 993, security: "tls" },
        smtp: { host: "smtp.self.example", port: 465, security: "tls" },
        user: "ada@self.example", sent_copy: true
    })

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function click(item) {
        check(item && item.visible && item.enabled, "clickable: " + (item ? item.text || item.label : "null"))
        if (item) events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    function type(text) {
        for (const c of text) events.keyClickChar(c, Qt.NoModifier, -1)
    }

    TestEvent { id: events }

    AddAccount {
        id: flow
        anchors.fill: parent
        googleSignIn: true
        firstRun: false
    }

    StepDriver {
        id: driver
        timeout: 3000
        steps: [
            { what: "the chooser shows", until: () => flow.settled && flow.step === "welcome",
              then: () => {
                  Theme.motionScale = 0
                  click(flow.otherButton)
              } },
            { what: "the address", until: () => flow.settled && flow.step === "address" && flow.addressField.input.activeFocus,
              then: () => {
                  type("ada@self.example")
                  AccountSetup.found(JSON.stringify({
                      address: "ada@self.example", duplicate: false, known: "", name: "self.example",
                      source: "none", from: "none", verified: false, calendar: false,
                      calendar_host: null, profile: "generic", fallback_user: null,
                      help: { app_password: null, settings: null, plans: null },
                      settings: test.settings, jmap: null
                  }))
              } },
            { what: "nothing found", until: () => flow.settled && flow.result === "notFound",
              then: () => click(flow.primaryButton) },
            { what: "the server form, on IMAP", until: () => flow.settled && flow.step === "manual" && flow.imapHostField.input.activeFocus,
              then: () => {
                  check(!flow.jmapServerField.visible, "no JMAP field on IMAP")
                  const kinds = flow.serverKindField
                  events.mouseClick(kinds, kinds.width * 3 / 4, kinds.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
              } },
            { what: "a click on JMAP: its one field", until: () => flow.jmapServerField.visible && !flow.imapHostField.visible,
              then: () => {
                  click(flow.passwordField.input)
                  type("app-password")
                  check(!flow.primaryButton.enabled, "no Connect without a server")
                  click(flow.jmapServerField.input)
                  type("mail.self.example")
                  check(flow.primaryButton.enabled, "Connect with a server and a password")
                  click(flow.primaryButton)
              } },
            { what: "the check runs", until: () => flow.busy === "imap",
              then: () => {
                  const request = flow.checkRequest()
                  check(request.jmap_server === "mail.self.example" && request.jmap === null,
                        "the check gets the typed server, got " + JSON.stringify(request))
                  check(flow.mailHostShown === "mail.self.example", "the steps name it, got " + flow.mailHostShown)
                  AccountSetup.checked(JSON.stringify({ ok: false, side: "imap", kind: "not_found" }))
              } },
            { what: "no JMAP there: the field says so", until: () => flow.settled && flow.jmapServerField.visible
                  && flow.jmapServerField.error.includes("mail.self.example"),
              then: () => click(flow.primaryButton) },
            { what: "the second check", until: () => flow.busy === "imap",
              then: () => AccountSetup.checked(JSON.stringify({ ok: false, side: "imap", kind: "connect" })) },
            { what: "a server it cannot use: the banner", until: () => flow.settled && flow.problemBanner.visible,
              then: () => {
                  check(flow.problemBanner.text.includes("JMAP") && !flow.problemBanner.text.includes("993"),
                        "the banner is about JMAP, got " + flow.problemBanner.text)
                  flow.serverKindField.activated("imap")
                  check(!flow.problemBanner.visible, "the switch clears the problem")
                  check(flow.checkRequest().jmap_server === null, "IMAP: no JMAP server in the request")
                  flow.serverKindField.activated("jmap")
                  click(flow.primaryButton)
              } },
            { what: "the third check", until: () => flow.busy === "imap",
              // An Archive folder is missing, so the limits page shows what passed.
              then: () => AccountSetup.checked(JSON.stringify({ ok: true, can_move: true, has_archive: false,
                  settings: test.settings, jmap: test.session })) },
            { what: "JMAP passed", until: () => flow.settled && flow.step === "limits",
              then: () => {
                  check(flow.statusCard.detail === "mail.self.example · JMAP", "the server, got " + flow.statusCard.detail)
                  check(flow.saveRequest().jmap === test.session, "the save makes a JMAP account")
              } }
        ]
    }
}
