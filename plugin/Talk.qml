import QtQuick
import Quickshell
import Quickshell.Io
import "."

// The conversation with the assistant: what was said, what each account is at, and what waits for a yes.
Stage {
  id: talk
  cardWidth: 720; level: 0.47
  from: Store.seat
  brought: Store.returning
  signal tucked()
  readonly property real room: (screen ? screen.height : 1080) * 0.78
  cardHeight: Math.min(room, head.height + foot.height + topic.height + (said.length ? Math.max(120, view.contentHeight + 20) : empty.height + 34))
  focusItem: ask.input
  // It is the assistant that breathes: as it comes, and when it is asked something.
  air: 0.6; airFrom: Qt.point(36, 30)
  readonly property bool asked: Services.busy > 0
  onAskedChanged: if (asked && open) breathe()

  readonly property string name: Services.name
  function t(k) { return Store.t("as." + k) }
  readonly property var said: Services.said.filter(function(j) { return !(j.auto && j.state === "queued") && j.began >= Services.since }).slice(0, 14)
  function anew() { Services.anew(); ask.input.forceActiveFocus() }

  // While this is in sight the answers do not come as notices too.
  Sight { id: sight }
  Timer { interval: 15000; running: talk.open; repeat: true; triggeredOnStart: true; onTriggered: { sight.setText(String(Math.floor(Date.now() / 1000))); Services.look() } }
  onOpenChanged: { Services.talking = open; if (!open && screen) Store.settleSeat(screen.name); if (!open) Services.left = Math.floor(Date.now() / 1000); if (open) Qt.callLater(function() { Store.returning = false }); if (!open) Services.chosen = null; if (open) { view.follow(); attached.reload(); talk.bring(attached.text().trim()) } else { sight.setText("0"); words = ""; picture = "" } }
  Component.onDestruction: if (open) Services.talking = false

  // ---- what goes along: a text that was selected, or a piece of the screen
  property string words: ""
  property string picture: ""
  property var files: []
  FileView { id: listed; path: Services.kept + "team/files.txt"; printErrors: false; preload: false; blockLoading: true; blockAllReads: true }
  FileView { id: attached; path: Services.kept + "team/attached.txt"; printErrors: false; blockLoading: true; blockAllReads: true }
  FileView { id: material; path: Services.kept + "team/selection.txt"; printErrors: false; preload: false; blockLoading: true; blockAllReads: true }
  function bring(what) {
    words = ""; picture = ""; files = []
    if (what === "text") { material.reload(); words = material.text().trim() } else if (what === "image") picture = Services.kept + "team/screen.png"; else if (what === "files") { listed.reload(); files = listed.text().split("\n").filter(Boolean) }
    if (what) attached.setText("")
  }

  // What was touched outside goes along with what is said next.
  readonly property var chosen: Services.chosen
  function send(text) { text = text.trim(); if (!text && !picture) return; if (files.length && !words && !picture) listed.setText(files.join("\n") + "\n"); Services.send(chosen && text ? text + " (" + [chosen.title, chosen.url].filter(Boolean).join(", ") + ")" : text, words, picture, files.length > 0); Services.chosen = null }
  Connections { target: Services; function onSent() { ask.text = ""; talk.words = ""; talk.picture = ""; talk.files = []; view.follow() } }
  function setup() { talk.dismissed(); if (screen) Store.panelRequested("settings", screen.name) }
  // The newest thing that waits for a yes answers to the keyboard.
  readonly property var pending: { for (var i = 0; i < said.length; i++) { var a = said[i].acts || []; for (var n = 0; n < a.length; n++) if (!a[n].state) return { id: said[i].id, at: n } } return null }
  signal agreed(string id, int at)

  component Plain: Label { font.pixelSize: 11; color: Look.dim }
  Aura { radius: talk.radius; busy: Services.busy > 0 && talk.open; opacity: Services.busy > 0 ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Pace.turn } } }

  // ---- who is here
  Item {
    id: head
    width: parent.width; height: 58
    Sigil { x: 22; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 1; size: 27; busy: Services.busy > 0; calling: Services.waiting > 0; visible: talk.open }
    Column {
      x: 62; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 2; spacing: 1
      Label { text: talk.name; font.pixelSize: 16; font.weight: Font.DemiBold; font.family: Look.display }
      Plain { text: { var up = Services.busy; return up ? talk.t(up === 1 ? "busy.one" : "busy").replace("%1", up) : talk.t("ready") } }
    }
    Row {
      anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 4
      Chip { visible: talk.said.length > 0; base: "transparent"; text: talk.t("anew"); onClicked: talk.anew() }
      Chip { base: "transparent"; text: talk.t("setup"); onClicked: talk.setup() }
      Press { tip: "tuck"; width: 32; height: 32; radius: 16; onClicked: talk.tucked(); Glyph { anchors.centerIn: parent; text: "󰖰"; font.pixelSize: 13; color: Look.dim } }
      Press { tip: "close"; width: 32; height: 32; radius: 16; onClicked: talk.dismissed(); Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 13; color: Look.dim } }
    }
    Rectangle { anchors.bottom: parent.bottom; x: 22; width: parent.width - 44; height: 1; color: Look.line }
  }

  // The thing that was touched, by itself above the conversation.
  Item {
    id: topic
    visible: !!talk.chosen; width: parent.width; height: visible ? about.height + 22 : 0; y: head.height
    Rectangle { x: 12; y: 10; width: parent.width - 24; height: about.height + 8; radius: 16; color: Look.fill }
    Matter { id: about; x: 26; y: 14; width: parent.width - 52; one: talk.chosen || ({}); onWent: talk.dismissed(); onAsked: function(text) { Services.chosen = null; talk.send(text) } }
  }

  Column {
    id: empty
    visible: !talk.said.length
    x: 22; y: head.height + topic.height + 18; width: parent.width - 44; spacing: 12
    Label { width: parent.width; wrapMode: Text.Wrap; text: talk.t("empty"); color: Look.dim }
    Flow {
      width: parent.width; spacing: 8
      Chip { text: talk.t("brief.now"); onClicked: Services.run(["assistant", "now", "brief"]) }
      Repeater { model: ["try.pc", "try.crash", "try.look"]; Chip { required property string modelData; text: talk.t(modelData); onClicked: talk.send(text) } }
      Repeater { model: Services.links.filter(function(l, i, all) { return l.state === "on" && Services.conf.links[l.key + " " + l.id] && all.findIndex(function(o) { return o.id === l.id }) === i }).slice(0, 3); Chip { required property var modelData; text: talk.t("try.link").replace("%1", modelData.name); onClicked: talk.send(text) } }
    }
  }

  Flickable {
    id: view
    visible: talk.said.length > 0
    anchors { left: parent.left; right: parent.right; top: topic.bottom; bottom: foot.top; topMargin: topic.visible ? 6 : 1; leftMargin: 22; rightMargin: 22 }
    clip: true; boundsBehavior: Flickable.StopAtBounds
    topMargin: 10; bottomMargin: 10; contentHeight: lines.height
    // The last thing said is what is in sight: when it opens, and while answers arrive and grow. Going up lets go of it, and
    // what is being read then stays where it is, whatever comes below or leaves above; coming back down takes it again.
    property bool last: true
    property Item held: null
    property real off: 0
    // Asked each time: what changes calls these before the bindings have followed.
    function end() { return Math.max(-topMargin, contentHeight + bottomMargin - height) }
    function follow() { last = true; reel.stop(); toEnd() }
    function toEnd() { if (moving || reel.going) return; if (last) contentY = end(); else if (held) contentY = Math.max(-topMargin, Math.min(end(), held.y + off)) }
    function hold() { last = reel.aim > end() - 24; held = last ? null : lines.childAt(1, Math.max(0, contentY)); off = held ? contentY - held.y : 0 }
    onContentHeightChanged: toEnd()
    onHeightChanged: toEnd()
    onMovementEnded: hold()
    Reel { id: reel; flick: view; onTurned: view.last = aim > view.end() - 24; onGoingChanged: if (!going) { view.hold(); view.toEnd() } }
    property int reached: 3
    FrameAnimation { running: talk.open && view.reached < talk.said.length; onTriggered: view.reached++ }
    Column {
      id: lines
      width: view.width; spacing: 22
      Repeater {
        // The newest at once, the older ones above it one in each frame: the first opening does not wait for all of them.
        model: ScriptModel { values: talk.said.slice(0, view.reached).map(function(j) { return j.id }).reverse() }
        delegate: Column {
          id: row
          required property string modelData
          readonly property var job: talk.said.find(function(j) { return j.id === row.modelData }) || ({ id: "", state: "", kind: "" })
          readonly property bool going: Services.going(job)
          readonly property string more: job.details || ""
          property bool wide: false
          width: view.width; spacing: 10

          // What the person said
          Item {
            visible: row.job.kind !== "brief" && row.job.kind !== "news"; width: parent.width; height: visible ? mine.height : 0
            Rectangle {
              id: mine
              anchors.right: parent.right; width: Math.min(parent.width * 0.82, asked.implicitWidth + 30); height: asked.height + 18; radius: 16; color: Look.fillHover
              Label { id: asked; x: 15; y: 9; width: Math.min(implicitWidth, row.width * 0.82 - 30); wrapMode: Text.Wrap; elide: Text.ElideNone; text: row.job.ask || talk.t("kind." + row.job.kind) }
            }
          }
          Plain { visible: row.job.kind === "brief" || row.job.kind === "news"; font.pixelSize: 12; text: talk.t(row.job.kind) + ", " + Services.when(row.job.began || 0) }

          // What each account is at
          Doing { id: pace; visible: row.going && !(row.job.parts || []).length; job: row.job }
          Column {
            visible: row.going && (row.job.parts || []).length > 0; width: parent.width; spacing: 6
            Repeater {
              model: (row.job.parts || []).length
              Rectangle {
                id: part
                required property int index
                readonly property var one: (row.job.parts || [])[index] || ({ ids: [], step: "", who: "", what: "" })
                readonly property bool over: one.step === "done" || one.step === "failed"
                width: row.width; height: 42; radius: 12; color: Look.fill
                Row {
                  x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                  Repeater { model: part.one.ids; ServiceMark { required property string modelData; service: modelData; size: 18; anchors.verticalCenter: parent.verticalCenter } }
                  Symbol { visible: !part.one.ids.length; name: part.one.desk ? "cpu" : "wired"; size: 16; color: Look.dim; anchors.verticalCenter: parent.verticalCenter }
                  Label { text: part.one.what || talk.t("web"); anchors.verticalCenter: parent.verticalCenter }
                  Plain { text: part.one.who || ""; anchors.verticalCenter: parent.verticalCenter }
                }
                Row {
                  anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                  Plain { text: talk.t("step." + part.one.step); color: part.one.step === "failed" ? Look.warn : Look.dim; anchors.verticalCenter: parent.verticalCenter }
                  Beat { visible: !part.over; on: !part.over; anchors.verticalCenter: parent.verticalCenter }
                  Glyph { visible: part.one.step === "done"; text: "󰄬"; font.pixelSize: 14; color: Look.accent; anchors.verticalCenter: parent.verticalCenter }
                }
              }
            }
            Row { visible: row.job.step === "write"; spacing: 10; Beat { anchors.verticalCenter: parent.verticalCenter } Label { font.pixelSize: 12; color: Look.dim; text: talk.t("step.join") } }
          }

          // The answer
          Said { visible: !row.going && said !== ""; font.pixelSize: 14; color: row.job.state === "failed" ? Look.warn : Look.text; said: (row.job.state === "failed" ? talk.t("failed") : row.job.state === "cancelled" ? talk.t("cancelled") : row.job.cause || "") }
          Said { visible: !row.going && said !== ""; said: row.job.did || "" }
          Column {
            visible: !row.going && (row.job.shows || []).length > 0; width: parent.width; spacing: 8
            Repeater { model: (row.job.shows || []).length; Figure { required property int index; one: (row.job.shows || [])[index] || ({}) } }
          }
              Column {
            visible: !row.going && (row.job.items || []).length > 0; width: parent.width; spacing: 2
            Repeater { model: (row.job.items || []).length; Matter { required property int index; one: (row.job.items || [])[index] || ({}); onWent: talk.dismissed(); onAsked: function(text) { talk.send(text) } } }
          }
          Item {
            visible: !row.going && row.more !== ""; width: parent.width; height: Math.min(rest.height, row.wide || rest.height < 330 ? rest.height : 260); clip: true
            Said { id: rest; color: Qt.tint(Look.dim, Qt.alpha(Look.text, 0.4)); said: row.more }
          }
          Chip { visible: !row.going && rest.height >= 330; x: -10; base: "transparent"; text: talk.t(row.wide ? "less" : "more"); onClicked: row.wide = !row.wide }

          Repeater {
            model: (row.job.acts || []).length
            Approval { id: act; required property int index; job: row.job; at: index; Connections { target: talk; function onAgreed(id, at) { if (id === row.job.id && at === act.index) act.agree() } } }
          }

          // A step that needs the password of the computer, with the command in sight. One that is not known here is only copied.
          Plain { visible: step.visible && !row.job.can; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 12; text: talk.t("hand") }
          Rectangle {
            id: step
            visible: !row.going && !!row.job.command && !row.job.applied && row.job.state !== "undone"
            width: parent.width; height: order.height + 28; radius: 16; color: Look.fill
            Label { id: order; x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - apply.width - 44; wrapMode: Text.WrapAnywhere; elide: Text.ElideNone; font.family: "monospace"; font.pixelSize: 12; text: row.job.command || "" }
            Chip { id: apply; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; strong: true; text: talk.t(row.job.can ? "apply" : taken.running ? "copied" : "copy"); onClicked: { if (row.job.can) Services.run(["apply", row.job.id]); else { Quickshell.clipboardText = row.job.command; taken.restart() } } Timer { id: taken; interval: 1600 } }
          }
          Flow {
            visible: !row.going; width: parent.width; spacing: 8
            Chip { visible: row.job.state === "failed" && !!row.job.ask; text: talk.t("again"); onClicked: talk.send(row.job.ask) }
            Chip { visible: (row.job.moves || []).length > 0 && row.job.state === "plan"; strong: true; text: talk.t("move").replace("%1", (row.job.moves || []).length); onClicked: Services.run(["do", row.job.id]) }
            Chip { visible: row.job.state === "fixed" && ((row.job.files || []).length > 0 || (row.job.back || []).length > 0 || (row.job.moved || []).length > 0); text: talk.t("undo"); onClicked: Services.run(["undo", row.job.id]) }
            Repeater {
              model: talk.said.length && row.modelData === talk.said[0].id ? (row.job.next || []) : []
              Rectangle {
                id: idea
                required property string modelData
                width: Math.min(row.width, probe.advanceWidth + 30); height: phrase.height + 16; radius: 12; color: hover.containsPress ? Qt.tint(Look.fillHover, Qt.alpha(Look.text, 0.07)) : hover.containsMouse ? Look.fillHover : Look.fill
                scale: sink.value; Give { id: sink; touch: hover }
                Behavior on color { id: tone; enabled: !(tone.targetValue && Qt.colorEqual(tone.targetValue, Qt.tint(Look.fillHover, Qt.alpha(Look.text, 0.07)))); ColorAnimation { duration: tone.targetValue && Qt.colorEqual(tone.targetValue, Look.fill) ? Pace.unlit : Pace.lit } }
                TextMetrics { id: probe; font.family: Look.font; font.pixelSize: 12; font.weight: Font.Medium; text: idea.modelData }
                Label { id: phrase; x: 13; y: 8; width: parent.width - 26; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 12; text: idea.modelData }
                MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: talk.send(idea.modelData) }
              }
            }
          }
          Item {
            width: parent.width; height: 20
            Plain { height: parent.height; text: row.going ? (row.job.name || "") : (row.job.name || "") + ", " + Services.when(row.job.at || 0) }
            Row {
              anchors.right: parent.right; spacing: 2
              Press { visible: !row.going && !!row.job.cause; width: copy.implicitWidth + 16; height: 22; radius: 7; Plain { id: copy; anchors.centerIn: parent; text: talk.t(copied.running ? "copied" : "copy") } onClicked: { Quickshell.clipboardText = [row.job.cause, row.more].concat((row.job.shows || []).map(function(s) { return s.kind === "table" ? s.title + "\n" + [s.columns].concat(s.rows).map(function(r) { return r.join("\t") }).join("\n") : s.points ? s.title + "\n" + s.points.map(function(p) { return p.label + "\t" + p.values.join("\t") }).join("\n") : "" })).filter(Boolean).join("\n\n"); copied.restart() } Timer { id: copied; interval: 1600 } }
              Press { visible: pace.visible && row.job.kind === "ask" && row.job.state === "working" && row.job.step !== "write" && pace.past >= 30; width: sooner.implicitWidth + 16; height: 22; radius: 7; Plain { id: sooner; anchors.centerIn: parent; text: talk.t("now") } onClicked: Services.run(["now", row.job.id]) }
              Press { visible: row.going; width: stop.implicitWidth + 16; height: 22; radius: 7; Plain { id: stop; anchors.centerIn: parent; text: talk.t("stop") } onClicked: Services.run(["cancel", row.job.id]) }
            }
          }
        }
      }
    }
  }

  // ---- saying it
  Item {
    id: foot
    anchors.bottom: parent.bottom; width: parent.width; height: 66 + (along.visible ? along.height + 8 : 0)
    Item {
      id: along
      visible: talk.words !== "" || talk.picture !== "" || talk.files.length > 0; x: 22; width: parent.width - 44; height: talk.picture ? 76 : 34
      Image { visible: talk.picture !== ""; height: parent.height; width: Math.min(implicitWidth * height / Math.max(1, implicitHeight), parent.width - 60); source: talk.picture ? "file://" + talk.picture : ""; cache: false; asynchronous: true; sourceSize.height: 320; fillMode: Image.PreserveAspectFit; horizontalAlignment: Image.AlignLeft; smooth: true; mipmap: true }
      Column { visible: talk.words !== ""; width: parent.width - 50; spacing: 1; Plain { text: talk.t("selected").replace("%1", talk.words.length) } Label { width: parent.width; maximumLineCount: 1; text: talk.words.replace(/\s+/g, " ") } }
      Row {
        visible: talk.files.length > 0; height: parent.height; spacing: 10
        FileFace { width: 28; height: 28; pixels: 48; anchors.verticalCenter: parent.verticalCenter; entry: ({ path: talk.files[0] || "", name: (talk.files[0] || "").split("/").pop(), dir: (talk.files[0] || "").split("/").pop().indexOf(".") < 0 }) }
        Label { height: parent.height; width: Math.min(implicitWidth, along.width - 90); text: talk.files.length === 1 ? talk.files[0].split("/").pop() : talk.t("files").replace("%1", talk.files.length) }
      }
      Press { tip: "detach"; anchors.right: parent.right; width: 30; height: 30; radius: 9; onClicked: { talk.words = ""; talk.picture = ""; talk.files = [] } Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 13; color: Look.dim } }
    }
    Field {
      id: ask
      anchors { bottom: parent.bottom; bottomMargin: 14; left: parent.left; leftMargin: 14; right: mic.visible ? mic.left : go.left; rightMargin: 8 }
      height: 42; size: 14; hint: talk.chosen ? talk.t("on") : talk.pending && !text ? talk.t("hint.yes") : talk.t("hint").replace("%1", talk.name)
      onAccepted: talk.send(text)
      Component.onCompleted: text = Services.draft
      onTextChanged: Services.draft = text
      input.Keys.onPressed: function(e) { if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && e.modifiers & Qt.ControlModifier && talk.pending && !text) { talk.agreed(talk.pending.id, talk.pending.at); e.accepted = true } else if (e.key === Qt.Key_PageUp || e.key === Qt.Key_PageDown) reel.key(e) }
      input.Keys.onEscapePressed: if (text) text = ""; else talk.dismissed()
      input.Keys.onUpPressed: { var last = talk.said.find(function(j) { return j.kind === "ask" }); if (last && !text) { text = last.ask; input.cursorPosition = text.length } }
    }
    // What is said is written in the field by the dictation of the system.
    Press {
      id: mic
      tip: Services.hearing ? "dictate.stop" : "dictate"
      visible: Services.dictates
      anchors { bottom: parent.bottom; bottomMargin: 14; right: go.left; rightMargin: 8 }
      width: 42; height: 42; radius: 14; base: Services.hearing ? Look.crit : Look.fill; hover: Services.hearing ? Qt.lighter(Look.crit, 1.1) : Look.fillHover
      onClicked: { ask.input.forceActiveFocus(); Services.dictate() }
      Symbol { anchors.centerIn: parent; name: "mic"; size: 18; color: Services.hearing ? "#ffffff" : Look.dim }
      Rectangle { anchors.fill: parent; radius: 14; color: "transparent"; border.width: 2; border.color: Look.crit; visible: Services.hearing; opacity: 0; scale: 1; SequentialAnimation on opacity { running: Services.hearing && talk.visible; loops: Animation.Infinite; NumberAnimation { from: 0.7; to: 0; duration: 1100 } } SequentialAnimation on scale { running: Services.hearing && talk.visible; loops: Animation.Infinite; NumberAnimation { from: 1; to: 1.28; duration: 1100 } } }
    }
    Press {
      id: go
      tip: "send"
      anchors { bottom: parent.bottom; bottomMargin: 14; right: parent.right; rightMargin: 14 }
      width: 42; height: 42; radius: 14; base: Look.accent; hover: Qt.lighter(Look.accent, 1.12); enabled: ask.text.trim() !== "" || talk.picture !== ""; opacity: enabled ? 1 : 0.35
      Glyph { anchors.centerIn: parent; text: "󰁝"; font.pixelSize: 18; color: Look.accentText }
      onClicked: talk.send(ask.text)
    }
    Plain { visible: Services.wrong; anchors.bottom: parent.bottom; anchors.bottomMargin: 1; x: 28; font.pixelSize: 10; color: Look.warn; text: talk.t("wrong") }
  }
}
