import QtQuick
import QtQuick.Layouts
import QtTest
import Hyperbox
import Hyperbox.Ui
import "../../../ui/tests/support"

// Run by crates/app/tests/qml.rs. A PDF on the demo thread "Contract draft v3" is a plain file
// row, without a preview thumbnail before or after its download.
Item {
    id: test
    readonly property bool busy: driver.busy

    width: 1280
    height: 800

    function check(ok, what) {
        if (!ok) console.error("FAIL: " + what)
    }
    function openThread(subject) {
        for (let i = 0; i < inbox.threadCount; i++)
            if (inbox.data(inbox.index(i, 0), 0x0100 + 2) === subject) return reader.open(inbox.threadId(i))
        console.error("FAIL: no thread " + subject)
    }
    function tile(i) {
        const all = stack.children.filter(c => c.toString().startsWith("MessageCard") && c.visible)
        return all.length > 0 ? all[all.length - 1].attachmentTile(i) : null
    }
    function messageId() { return stack.messages[stack.messages.length - 1].id }

    ThreadListModel { id: inbox }
    ThreadReader { id: reader }

    RowLayout {
        anchors.fill: parent
        ReaderPane {
            id: pane
            Layout.fillWidth: true
            Layout.fillHeight: true
            MessageStack {
                id: stack
                Layout.fillWidth: true
                messages: reader.json.length > 0 ? JSON.parse(reader.json).messages : []
                openMessages: {
                    const open = {}
                    if (messages.length > 0) open[messages[messages.length - 1].id] = true
                    return open
                }
                reader: reader
                flickable: pane.flickable
            }
        }
    }

    TestCase { id: input; when: false }

    StepDriver {
        id: driver
        timeout: 8000
        steps: [
            { what: "the demo syncs", until: () => inbox.threadCount === 16,
              then: () => test.openThread("Contract draft v3") },
            { what: "the message shows its PDF", until: () => stack.messages.length > 0 && test.tile(2) !== null,
              then: () => {
                  check(test.tile(2).kind === "pdf", "file 3 is the PDF, got " + test.tile(2).kind)
                  check(test.tile(2).plainFile && test.tile(2).height === 38, "a PDF is a slim file row, got " + test.tile(2).height)
                  check(!test.tile(2).thumbnailShown, "a plain file has no page preview")
                  stack.preview(test.messageId(), 2)
              } },
            { what: "the PDF arrives", until: () => stack.previewer.phase === "ready",
              then: () => input.keyClick(Qt.Key_Escape) },
            { what: "the PDF row keeps its file and shows no page", until: () => !stack.previewer.visible && test.tile(2).source.toString().startsWith("file:"),
              then: () => check(!test.tile(2).thumbnailShown, "a plain file row has no thumbnail") },
        ]
    }
}
