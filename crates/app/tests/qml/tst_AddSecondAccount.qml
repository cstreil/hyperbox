import QtQuick
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Enter through Settings in a populated demo. Discovery stays offline. This fork's app offers
// Google through the app password page and no Microsoft accounts: Gmail in the chooser, a typed
// Gmail address accepted, Google accounts from other mail apps included, a Microsoft address
// refused and Microsoft accounts of other mail apps hidden.
Item {
    id: test
    readonly property bool busy: driver.busy
    property int existingAccounts
    readonly property string address: "onboarding@fastmail.com"
    readonly property var shell: main.contentItem.children[0].children.find(c => c.item?.compose)?.item ?? null
    readonly property var settings: main.contentItem.children[0].children.find(c => c.item?.removeDialog)?.item ?? null
    readonly property var pages: settings?.pages ?? null
    readonly property var flow: pages?.children.find(c => c.item?.otherButton)?.item ?? null

    Main { id: main }
    TestEvent { id: events }

    function check(ok, message) {
        if (!ok) console.error("FAIL: " + message)
    }
    function button(parent, name) {
        for (const item of parent.children) {
            if (!item.visible) continue
            if (item.clicked !== undefined && (item.text === name || item.Accessible.name === name)) return item
            const match = button(item, name)
            if (match) return match
        }
        return null
    }
    function click(item) {
        if (!item?.visible || !item.enabled) {
            check(false, "expected a visible enabled button")
            return
        }
        events.mouseClick(item, item.width / 2, item.height / 2, Qt.LeftButton, Qt.NoModifier, -1)
    }
    function accountCount() { return JSON.parse(MailService.accountsJson).length }

    StepDriver {
        id: driver
        windows: [main]
        interval: 35
        timeout: 3000
        steps: [
            { what: "the demo inbox has existing accounts", until: () => main.visible && shell && accountCount() > 1,
              then: () => {
                  test.existingAccounts = accountCount()
                  Theme.motionScale = 0
                  click(button(main.contentItem, "Settings"))
              } },
            { what: "Settings opens", until: () => settings?.visible,
              then: () => click(button(settings.nav, "Accounts")) },
            { what: "Accounts opens", until: () => pages.accountList.visible,
              then: () => click(button(pages, "Add account")) },
            { what: "adding another account offers the chooser", until: () => flow?.settled && flow.step === "welcome",
              then: () => {
                  check(flow.googleButton.visible && flow.googleButton.text === "Continue with Gmail", "the Gmail button, got " + flow.googleButton.text)
                  check(flow.googleButton.tooltip.includes("not part of this fork"), "the tooltip, got " + flow.googleButton.tooltip)
                  check(!flow.microsoftButton.visible, "no Microsoft button")
                  check(flow.otherButton.text === "Other provider" && flow.otherButton.visible && flow.otherButton.variant === "ghost", "Other provider as a ghost")
                  check(flow.googleButton.activeFocus, "the focus on Gmail")
                  const account = (kind, address) => ({ kind: kind, address: address, added: false, found: {} })
                  const before = flow.mailApps
                  Migrate.scanned(JSON.stringify([
                      { app: "geary", name: "Geary", accounts: [account("google", "a@gmail.com"), account("imap", "b@example.com")] },
                      { app: "evolution", name: "Evolution", accounts: [account("microsoft", "c@outlook.com")] }]))
                  check(flow.mailApps.length === 1 && flow.mailApps[0].accounts.length === 2
                        && flow.mailApps[0].accounts[0].kind === "google" && flow.mailApps[0].accounts[1].kind === "imap",
                        "the Google and IMAP accounts of the other apps, with Microsoft hidden, got " + JSON.stringify(flow.mailApps))
                  flow.mailApps = before
                  click(flow.googleButton)
              } },
            { what: "Gmail opens the app password page", until: () => flow.settled && flow.step === "gmailPassword" && flow.addressField.input.activeFocus,
              then: () => {
                  check(flow.sceneTitle.text === "Sign in with an app password", "the title, got " + flow.sceneTitle.text)
                  check(flow.signInOffBanner.visible && flow.signInOffBanner.text === "Google sign-in in the browser is not part of this fork. Use an app password.", "the notice, got " + flow.signInOffBanner.text)
                  check(flow.quietLinks.visible && flow.quietLinks.links.length === 1 && flow.quietLinks.links[0].key === "ownapp", "only the own app link")
                  click(flow.backButton)
              } },
            { what: "Back: the chooser", until: () => flow.settled && flow.step === "welcome",
              then: () => click(flow.otherButton) },
            { what: "a Gmail address", until: () => flow.settled && flow.step === "address" && flow.addressField.input.activeFocus,
              then: () => {
                  for (const c of "sam@gmail.com") events.keyClickChar(c, Qt.NoModifier, -1)
                  click(flow.primaryButton)
              } },
            { what: "a Gmail address opens the app password page", until: () => flow.settled && flow.step === "gmailPassword",
              then: () => {
                  check(flow.address === "sam@gmail.com" && flow.gmailFrom === "address", "the address and where it came from, got " + flow.address)
                  check(flow.signInOffBanner.visible, "the notice")
                  click(flow.backButton)
              } },
            { what: "Back: the address, kept", until: () => flow.settled && flow.step === "address" && flow.address === "sam@gmail.com",
              then: () => {
                  flow.addressField.input.text = "sam@outlook.com"
                  check(flow.addressField.error === "" && flow.found === null, "a new address clears the error and what was found")
                  click(flow.primaryButton)
              } },
            { what: "a Microsoft address is refused at its field", until: () => flow.settled && flow.addressField.error === "This version of Hyperbox does not add Microsoft accounts.",
              then: () => {
                  check(flow.step === "address" && flow.found === null && flow.addressField.input.activeFocus, "the address stays to correct")
                  flow.addressField.input.text = test.address
                  check(flow.addressField.error === "", "a new address clears the error")
                  click(flow.primaryButton)
              } },
            { what: "Fastmail signs in in the browser; the link takes an app password", until: () => flow.settled && flow.result === "fastmail" && flow.view === "found",
              then: () => click(flow.fastmailPasswordButton) },
            { what: "Fastmail discovery completes", until: () => flow.result === "provider",
              then: () => {
                  const s = flow.settings()
                  check(s.imap.host === "imap.fastmail.com" && s.imap.port === 993 && s.imap.security === "tls", "Fastmail IMAP")
                  check(s.smtp.host === "smtp.fastmail.com" && s.smtp.port === 465 && s.smtp.security === "tls", "Fastmail SMTP")
                  check(s.user === test.address, "Fastmail uses the full address")
                  // Another address: supply the discovery callback for a provider whose
                  // STARTTLS ports differ from the defaults.
                  flow.addressField.input.text = "someone@example.test"
                  AccountSetup.found(JSON.stringify({ source: "autoconfig", address: flow.address, name: "Example", settings: {
                      imap: { host: "in.example.test", security: "starttls", port: 1143 },
                      smtp: { host: "out.example.test", security: "starttls", port: 1587 },
                      user: "someone", sent_copy: true
                  }}))
              } },
            { what: "discovery populated both servers", until: () => flow.result === "settings",
              then: () => {
                  const s = flow.settings()
                  check(s.imap.security === "starttls" && s.imap.port === 1143, "kept the discovered IMAP port")
                  check(s.smtp.security === "starttls" && s.smtp.port === 1587, "kept the discovered SMTP port")
                  check(s.user === "someone", "kept the discovered login")
                  click(flow.backButton)
              } },
            { what: "Back forgets what was found: the address again", until: () => flow.settled && flow.view === "address" && flow.found === null,
              then: () => click(flow.backButton) },
            { what: "Back from address returns to the chooser", until: () => flow.settled && flow.step === "welcome",
              then: () => click(flow.cancelButton) },
            { what: "Cancel returns to the same Accounts page", until: () => !pages.adding && pages.accountList.visible,
              then: () => check(accountCount() === test.existingAccounts, "the demo accounts are intact") }
        ]
    }
}
