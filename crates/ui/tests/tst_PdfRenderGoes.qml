// env: MALLOC_PERTURB_=165
import QtQuick
import Hyperbox.Ui
import "support"

// A PDF on a message is a plain file row: it makes no PdfPageImage and opens no PDFium document,
// so creating and destroying such rows at once never leaves a PDF image behind or crashes the
// app. Qt PDF's PdfPageImage hands its document's file and QPdfDocument to the image reader
// thread; a tile that went right after it showed freed both while the reader thread read them
// (a crash at the first PDF opened, on macOS). Each round makes a row, gives every other one a
// thumbnail source in the same step, and destroys it 0 to 3 ms later; MALLOC_PERTURB_ fills freed
// memory, so a read after the free crashes. The last checks fail on any row that holds a
// PdfPageImage or shows a thumbnail.
Item {
    id: test
    readonly property bool busy: driver.busy
    width: 900
    height: 400

    readonly property url page: Qt.resolvedUrl("fixtures/page.pdf")
    readonly property url png: Qt.resolvedUrl("fixtures/wide-image.png")

    Component {
        id: tileComponent
        AttachmentTile { name: "invoice.pdf"; size: "5 KB"; kind: "pdf" }
    }

    Timer {
        id: churn
        readonly property int rounds: 200
        property int round: 0
        property var made: null
        readonly property bool done: round >= rounds && made === null
        interval: 0
        onTriggered: {
            if (made) made.destroy()
            made = null
            if (round >= rounds) return
            // Each file URL has its own query: a new reader job each round, not the cached image.
            made = tileComponent.createObject(test, { source: test.page + "?" + round })
            // As a message card binds a file that is here: the file first, then its thumbnail.
            if (round % 2 === 0) made.thumbnailSource = test.png
            round += 1
            interval = round % 4
            start()
        }
    }

    AttachmentTile { id: cached; name: "invoice.pdf"; size: "5 KB"; kind: "pdf"; source: test.page; thumbnailSource: test.png }
    property AttachmentTile bare: null

    function check(ok, what) { if (!ok) console.error("FAIL: " + what) }
    function holdsPdfPageImage(item) {
        if (String(item).startsWith("QQuickPdfPageImage")) return true
        for (const child of item.children) if (holdsPdfPageImage(child)) return true
        return false
    }

    StepDriver {
        id: driver
        steps: [
            { what: "the cached row has no page", until: () => cached.height > 0, then: () => {
                  test.check(cached.plainFile && !cached.thumbnailShown, "a PDF row shows no thumbnail")
                  test.check(!test.holdsPdfPageImage(cached), "the row holds no PdfPageImage")
                  churn.start()
              } },
            { what: "every round ended", timeout: 30000, until: () => churn.done },
            // The reader thread finishes any jobs it had started.
            { what: "the jobs after the last round", until: () => driver.waited >= 1000,
              then: () => test.bare = tileComponent.createObject(test, { source: test.page, y: 200 }) },
            { what: "a PDF row never holds a page image", until: () => test.bare.height > 0,
              then: () => {
                  test.check(!test.bare.thumbnailShown, "no thumbnail on a plain file row")
                  test.check(!test.holdsPdfPageImage(test.bare), "the row holds no PdfPageImage")
              } },
        ]
    }
}
