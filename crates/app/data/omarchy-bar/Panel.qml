import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Hyperbox in the bar: the glyph takes the urgent color when mail came since the popup was last
// open. The popup shows the unread mail and what is left of today; a choice opens it in Hyperbox.
Panel {
  id: root
  moduleName: "hyprpost.bar"
  ipcTarget: "hyprpost.bar"

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  readonly property string appId: "app.hyprpost.Hyprpost"

  // Hyperbox's time while the popup is open.
  property real now: Date.now()
  property int cursor: -1

  // Everything the keys reach, in the order of the popup.
  readonly property var choices: {
    if (!feed.ready) return [{ kind: "start" }]
    if (feed.setup) return [{ kind: "open" }]
    var all = [{ kind: "compose" }]
    feed.threads.forEach(function(t) { all.push({ kind: "thread", id: t.id, thread: t }) })
    if (moreThreads > 0) all.push({ kind: "inbox" })
    if (feed.calendars) {
      feed.today.forEach(function(e) { all.push({ kind: "event", id: e.id, event: e }) })
      if (feed.tomorrow) all.push({ kind: "event", id: feed.tomorrow.id, event: feed.tomorrow })
    }
    all.push({ kind: "mail" })
    all.push({ kind: "calendar" })
    return all
  }
  readonly property int moreThreads: Math.max(0, feed.unread - feed.threads.length)
  // The event that runs or comes next: the first timed one, as they are in order.
  readonly property int nextEvent: {
    for (var i = 0; i < feed.today.length; i++)
      if (!feed.today[i].allDay) return feed.today[i].id
    return -1
  }

  function indexOf(kind, id) {
    for (var i = 0; i < choices.length; i++)
      if (choices[i].kind === kind && (id === undefined || choices[i].id === id)) return i
    return -1
  }

  function choose(choice, join) {
    if (!choice) return
    if (choice.kind === "start") return start()
    var request = { "do": choice.kind }
    if (choice.kind === "thread") {
      request.id = choice.id
      request.account = choice.thread.account
    } else if (choice.kind === "event") {
      request.id = choice.id
      if (join && choice.event.join) request["do"] = "join"
      else request.date = choice.event.date
    }
    feed.send(request)
    root.close()
  }

  function start() {
    Quickshell.execDetached(["gapplication", "launch", root.appId])
    root.close()
  }

  function openApp() {
    if (!feed.send({ "do": "open" })) start()
  }

  function moveCursor(dx, dy) {
    var step = dy !== 0 ? dy : dx
    cursor = cursor < 0 ? 0 : Math.max(0, Math.min(choices.length - 1, cursor + step))
  }

  function time(ms) { return new Date(ms).toLocaleTimeString(locale, Locale.ShortFormat) }

  function sameDay(a, b) { return new Date(a).toDateString() === new Date(b).toDateString() }

  // Today the time, before that the day.
  function threadTime(ms) {
    return sameDay(ms, now) ? time(ms) : new Date(ms).toLocaleDateString(locale, "d. MMM").replace(/\.\.$/, ".")
  }

  function eventTime(e) {
    return e.allDay ? strings.t("allDay") : time(e.start)
  }

  // "in 25 minutes" in the hour before the next event, "now" while it runs.
  function eventNote(e) {
    if (e.allDay || e.id !== nextEvent) return ""
    if (e.start <= now) return strings.t("now")
    var minutes = Math.ceil((e.start - now) / 60000)
    return minutes <= 60 ? strings.tn("inMinutes", minutes).arg(Commons.I18n.formatNumber(minutes)) : ""
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onChoicesChanged: if (cursor >= choices.length) cursor = choices.length - 1
  onOpenedChanged: {
    cursor = -1
    now = Date.now() + feed.ahead
    if (!opened) return
    feed.connect()
    feed.send({ "do": "seen" })
    Qt.callLater(function() { if (panel.loadedContent) panel.loadedContent.forceActiveFocus() })
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Feed {
    id: feed
    home: String(root.setting("home", ""))
    onAheadChanged: root.now = Date.now() + ahead
    // Mail that comes while the popup is open is seen.
    onFreshChanged: if (fresh && root.opened) send({ "do": "seen" })
  }

  Timer {
    interval: 15000
    repeat: true
    running: root.opened
    onTriggered: root.now = Date.now() + feed.ahead
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    active: feed.fresh
    tooltipText: !feed.ready ? strings.t("notRunning")
      : feed.setup ? strings.t("setup")
      : feed.unread > 0 ? strings.tn("unread", feed.unread).arg(Commons.I18n.formatNumber(feed.unread))
      : strings.t("noMail")
    iconComponent: Component {
      Item {
        HyperboxIcon {
          anchors.centerIn: parent
          iconSize: button.iconSize
          mailWaits: feed.unread > 0 && feed.ready
          color: feed.fresh ? root.urgent : feed.ready ? root.barForeground : Qt.darker(root.barForeground, 1.55)
          Behavior on color { ColorAnimation { duration: Style.duration(160) } }
        }
      }
    }
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.MiddleButton) root.openApp()
      else if (buttonCode === Qt.LeftButton) root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(640))

    content: PanelKeyCatcher {
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onMoveRequested: function(dx, dy) { root.moveCursor(dx, dy) }
      onActivateRequested: function(modifiers) {
        if (root.cursor >= 0) root.choose(root.choices[root.cursor], (modifiers & Qt.ShiftModifier) !== 0)
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (!feed.ready || feed.setup) return
        if (t === "n" || t === "N") root.choose({ kind: "compose" })
        else if (t === "m" || t === "M") root.choose({ kind: "mail" })
        else if (t === "c" || t === "C") root.choose({ kind: "calendar" })
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        function reveal(item) {
          var top = item.mapToItem(contentItem, 0, 0).y
          if (top < contentY) contentY = Math.max(0, top - Style.space(6))
          else if (top + item.height > contentY + height)
            contentY = Math.min(contentHeight - height, top + item.height + Style.space(6) - height)
        }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(12)

          PanelHero {
            id: hero
            width: parent.width
            title: "Hyprpost"
            meta: !feed.ready ? strings.t("notRunning")
              : feed.setup ? strings.t("setup")
              : feed.unread > 0 ? strings.tn("unread", feed.unread).arg(Commons.I18n.formatNumber(feed.unread))
              : strings.t("noMail")
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconOpacity: feed.ready ? 1.0 : 0.5
            iconComponent: Component {
              HyperboxIcon {
                iconSize: Style.font.display
                color: root.foreground
                mailWaits: feed.unread > 0 && feed.ready
              }
            }
            trailingControl: Component { ChoiceButton { kind: "compose"; label: strings.t("compose"); visible: feed.ready && !feed.setup } }
          }

          Column {
            visible: feed.ready && !feed.setup && feed.threads.length > 0
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader { text: strings.t("unreadTitle"); foreground: root.foreground; fontFamily: root.fontFamily }

            Repeater {
              model: feed.threads
              ChoiceRow {
                required property var modelData
                choice: root.indexOf("thread", modelData.id)
                dot: feed.accounts > 1 ? modelData.color : ""
                title: modelData.from
                note: root.threadTime(modelData.date)
                detail: modelData.subject || strings.t("noSubject")
              }
            }
            ChoiceRow {
              visible: root.moreThreads > 0
              choice: root.indexOf("inbox")
              detail: strings.tn("moreThreads", root.moreThreads).arg(Commons.I18n.formatNumber(root.moreThreads))
            }
          }

          PanelSeparator { visible: feed.ready && !feed.setup && feed.calendars; foreground: root.foreground }

          Column {
            visible: feed.ready && !feed.setup && feed.calendars
            width: parent.width
            spacing: Style.space(6)

            PanelSectionHeader { text: strings.t("today"); foreground: root.foreground; fontFamily: root.fontFamily }

            Repeater {
              model: feed.today
              EventRow {}
            }
            Note { visible: feed.today.length === 0; text: strings.t("noEvents") }
            Note {
              visible: feed.more > 0
              text: strings.tn("moreEvents", feed.more).arg(Commons.I18n.formatNumber(feed.more))
            }
            PanelSectionHeader {
              visible: feed.tomorrow !== null
              topPadding: Style.space(6)
              text: strings.t("tomorrow")
              foreground: root.foreground
              fontFamily: root.fontFamily
            }
            Repeater {
              model: feed.tomorrow ? [feed.tomorrow] : []
              EventRow {}
            }
          }

          PanelSeparator { foreground: root.foreground }

          RowLayout {
            width: parent.width
            spacing: Style.space(8)
            // Mail and Calendar are as wide as each other.
            uniformCellSizes: true
            ChoiceButton {
              visible: !feed.ready
              Layout.fillWidth: true
              kind: "start"
              label: strings.t("start")
            }
            ChoiceButton {
              visible: feed.ready && feed.setup
              Layout.fillWidth: true
              kind: "open"
              label: strings.t("openApp")
            }
            ChoiceButton {
              visible: feed.ready && !feed.setup
              Layout.fillWidth: true
              kind: "mail"
              label: strings.t("openMail")
            }
            ChoiceButton {
              visible: feed.ready && !feed.setup
              Layout.fillWidth: true
              kind: "calendar"
              label: strings.t("openCalendar")
            }
          }
        }
      }

      component Note: Text {
        textFormat: Text.PlainText
        leftPadding: Style.space(10)
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }

      component ChoiceButton: Button {
        property string kind: ""
        property string label: ""
        readonly property int choice: root.indexOf(kind)
        text: label
        bordered: true
        foreground: root.foreground
        fontFamily: root.fontFamily
        hasCursor: root.cursor >= 0 && root.cursor === choice
        onHovered: function(on) { if (on) root.cursor = choice }
        onClicked: root.choose(root.choices[choice])
      }

      // Two lines (or one, `detail` alone) that open their choice.
      component ChoiceRow: CursorSurface {
        id: row
        property int choice: -1
        property string dot: ""
        property string lead: ""
        property string title: ""
        property string note: ""
        // Before the detail, in the accent color.
        property string soon: ""
        property string detail: ""
        property bool join: false

        width: parent ? parent.width : 0
        implicitHeight: content.implicitHeight + Style.space(10)
        foreground: root.foreground
        hasCursor: root.cursor >= 0 && root.cursor === choice
        onHasCursorChanged: if (hasCursor) flick.reveal(row)

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: root.cursor = row.choice
          onClicked: root.choose(root.choices[row.choice])
        }

        RowLayout {
          id: content
          anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
          anchors { leftMargin: Style.space(10); rightMargin: Style.space(10) }
          spacing: Style.space(10)

          Text {
            visible: row.lead !== ""
            Layout.preferredWidth: Style.space(72)
            Layout.alignment: Qt.AlignTop
            textFormat: Text.PlainText
            text: row.lead
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }
          Rectangle {
            visible: row.dot !== ""
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: Math.round((titleText.implicitHeight - height) / 2)
            implicitWidth: Style.space(7)
            implicitHeight: implicitWidth
            radius: width / 2
            color: row.dot !== "" ? row.dot : "transparent"
          }
          ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: Style.space(2)
            RowLayout {
              visible: row.title !== ""
              Layout.fillWidth: true
              spacing: Style.space(8)
              Text {
                id: titleText
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: row.title
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                elide: Text.ElideRight
              }
              Text {
                visible: text !== ""
                textFormat: Text.PlainText
                text: row.note
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
            RowLayout {
              visible: row.soon !== "" || row.detail !== ""
              Layout.fillWidth: true
              spacing: Style.space(8)
              Text {
                visible: text !== ""
                textFormat: Text.PlainText
                text: row.soon
                color: Commons.Color.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              Text {
                visible: text !== ""
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: row.detail
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
              }
            }
          }
          Button {
            visible: row.join
            text: strings.t("join")
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            onHovered: function(on) { if (on) root.cursor = row.choice }
            onClicked: root.choose(root.choices[row.choice], true)
          }
        }
      }

      component EventRow: ChoiceRow {
        required property var modelData
        choice: root.indexOf("event", modelData.id)
        dot: feed.accounts > 1 ? modelData.color : ""
        lead: root.eventTime(modelData)
        title: modelData.title || strings.t("noTitle")
        soon: root.eventNote(modelData)
        detail: modelData.place
        join: modelData.join
      }
    }
  }
}
