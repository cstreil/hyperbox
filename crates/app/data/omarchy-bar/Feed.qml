import QtQuick
import Quickshell
import Quickshell.Io

// What Hyperbox sends over its socket, one JSON object on a line, and what the person chose going
// back. The text in it comes from other people's mail: it is bounded here and shown as plain text.
Item {
  id: root

  // The folder of the Hyperbox profile; empty: the installed app's.
  property string home: ""
  readonly property string folder: home !== "" ? home : Quickshell.env("HOME") + "/.hyprpost"

  readonly property bool connected: socket.connected
  // Hyperbox answered; false before the first line and while it does not run.
  property bool ready: false
  property bool setup: false
  property bool fresh: false
  property bool calendars: false
  property int accounts: 0
  property int unread: 0
  property int more: 0
  // Hyperbox's clock less this one, in ms (its demo runs at its own time).
  property real ahead: 0
  property var threads: []
  property var today: []
  property var tomorrow: null

  function send(request) {
    if (!socket.connected) return false
    socket.write(JSON.stringify(request) + "\n")
    socket.flush()
    return true
  }

  function connect() {
    if (socket.connected) return
    socket.connected = false
    socket.connected = true
  }

  function text(value) { return typeof value === "string" ? value.slice(0, 200) : "" }
  function number(value) { return typeof value === "number" && isFinite(value) ? value : 0 }
  function count(value) { return Math.max(0, Math.min(999999, Math.floor(number(value)))) }
  function tint(value) { return /^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(String(value)) ? value : "" }
  function list(value, most) {
    return (Array.isArray(value) ? value : []).filter(function(v) { return v && typeof v === "object" }).slice(0, most)
  }
  function thread(t) {
    return { id: number(t.id), account: number(t.account), color: tint(t.color), from: text(t.from),
      subject: text(t.subject), date: number(t.date) }
  }
  function event(e) {
    return { id: number(e.id), title: text(e.title), allDay: e.allDay === true, start: number(e.start),
      end: number(e.end), date: text(e.date), place: text(e.place), join: e.join === true, color: tint(e.color) }
  }

  function read(line) {
    var data
    try { data = JSON.parse(line) } catch (e) { return }
    if (!data || typeof data !== "object") return
    root.setup = data.setup === true
    root.fresh = data.fresh === true
    root.calendars = data.calendars === true
    root.accounts = count(data.accounts)
    root.unread = count(data.unread)
    root.more = count(data.more)
    root.ahead = number(data.ahead)
    root.threads = list(data.threads, 5).map(thread)
    root.today = list(data.today, 6).map(event)
    root.tomorrow = data.tomorrow && typeof data.tomorrow === "object" ? event(data.tomorrow) : null
    root.ready = true
  }

  onFolderChanged: Qt.callLater(connect)

  Socket {
    id: socket
    path: root.folder + "/bar.sock"
    connected: true
    parser: SplitParser { onRead: function(line) { root.read(line) } }
    onConnectionStateChanged: if (!connected) {
      root.ready = false
      root.fresh = false
      root.threads = []
      root.today = []
      root.tomorrow = null
    }
  }

  // Hyperbox can start at any time, and no one tells: look again while it does not run.
  Timer {
    interval: 5000
    repeat: true
    running: !socket.connected
    onTriggered: root.connect()
  }
}
