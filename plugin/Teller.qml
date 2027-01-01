import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."

// The assistant on the desktop. Small, it says one thing at a time in a line. When something new comes it opens by itself,
// goes through what there is, one slide after the other, and folds again. Under the pointer it opens and stays.
Item {
  id: teller
  // The conversation that came out of here is open.
  property bool open: false
  // The desktop is in sight: nothing moves, and nothing is told, behind windows.
  property bool seen: true
  property bool hovered: false
  signal wanted()
  function t(k) { return Store.t("as." + k) }
  function pick(one) { Services.chosen = one; wanted() }

  readonly property var speech: Services.speech
  readonly property bool going: speech.kind === "busy"
  readonly property bool asks: speech.kind === "asks"
  readonly property var things: Services.matters
  readonly property var next: { var e = Store.nextEvent; if (!e) return null; var p = e.time.split(":"), m = (p[0] - Store.now.getHours()) * 60 + (p[1] - Store.now.getMinutes()); return m >= 0 && m <= 180 ? { time: e.time, title: e.title, left: m } : null }
  readonly property var slides: ["say"].concat(things.slice(0, 5).map(function(i) { return "thing " + Services.keyOf(i) }), next ? ["event"] : [], pc.score >= 0 ? ["pc"] : [])
  property int at: 0
  readonly property int count: slides.length
  onCountChanged: if (at >= count) at = Math.max(0, count - 1)

  // ---- open and folded
  property bool told: false
  readonly property bool folds: Look.prefs.aideFold !== false
  readonly property bool wide: !folds || open || hovered || told || (going && seen) || asks
  property bool owed: false
  property real toldAt: 0
  function tell() {
    if (!seen || open) { owed = !open; return }
    owed = false; toldAt = Date.now(); due = count; pass = 0
    if (!hovered) at = 0
    told = true
  }
  onSeenChanged: if (seen) { if (owed || Date.now() - toldAt > 1800000) wake.restart() } else { told = false; pass = 0 }
  Timer { id: wake; interval: 700; onTriggered: if (teller.seen) teller.tell() }
  Timer { running: true; interval: 2600; onTriggered: teller.tell() }
  readonly property string newest: speech.kind === "busy" ? "" : speech.kind + " " + speech.text + " " + (things.length ? Services.keyOf(things[0]) : "")
  property string before: ""
  property int had: 0
  onNewestChanged: { if (newest && before && newest !== before && (things.length >= had || speech.kind !== "left")) tell(); if (newest) before = newest; had = things.length }

  // ---- the walk through the slides
  property int due: 0
  property real pass: 0
  readonly property bool walking: seen && told && !hovered && !open && !going
  readonly property real reads: 4600 + Math.min(5200, sayOf(slides[at] || "say").length * 38)
  Timer {
    // One step for each pixel the mark fills.
    interval: 270; repeat: true; running: teller.walking
    onTriggered: { teller.pass += 270 / teller.reads; if (teller.pass >= 1) { teller.pass = 0; if (--teller.due <= 0 || teller.count < 2) { teller.told = false; back.restart() } else teller.go(1) } }
  }
  // The first slide comes back once it is folded and nobody sees it change.
  Timer { id: back; interval: 420; onTriggered: if (!teller.wide) teller.at = 0 }
  onHoveredChanged: if (hovered) { told = true; pass = 0; due = Math.max(due, 1) } else { due = 1; pass = 0.35 }
  function go(by) { if (count > 1) { at = (at + by + count) % count; pass = 0 } }
  // Folded, the line changes by itself.
  Timer { interval: 7000; repeat: true; running: teller.seen && !teller.wide && teller.count > 1; onTriggered: teller.at = (teller.at + 1) % teller.count }

  function show(s) { var i = slides.indexOf(s); if (i >= 0) { at = i; pass = 0 } }
  // How many things of each service, for the first slide.
  readonly property var kinds: { var out = []; things.slice(0, 5).forEach(function(i) { var k = out.find(function(o) { return o.id === (i.service || "") }); if (k) k.n++; else out.push({ id: i.service || "", n: 1, first: i }) }); return out.filter(function(o) { return o.id }).slice(0, 4) }
  function thingOf(s) { return things.find(function(i) { return "thing " + Services.keyOf(i) === s }) || null }
  // A slide in a line.
  function sayOf(s) {
    if (s === "event") return next ? next.time + "  " + next.title : ""
    if (s === "pc") return pc.line
    if (s === "say") return speech.text
    var one = thingOf(s); return one ? one.title : ""
  }

  // ---- the computer, from its record
  QtObject {
    id: pc
    readonly property int score: Services.past.score
    readonly property var found: Services.past.found
    readonly property var heat: Services.past.heat
    readonly property string line: found ? found.title : teller.t("pc.line").replace("%1", Math.round(Store.cpuTemp)).replace("%2", Math.round(Store.memUsed / Store.memTotal * 100))
  }
  Timer { interval: 600000; repeat: true; running: teller.seen; triggeredOnStart: true; onTriggered: Services.recall() }

  readonly property real pad: 18
  readonly property real stage: 106
  clip: true
  implicitHeight: wide ? 58 + stage + 26 + 36 + 16 : 62

  // One face goes before the other comes.
  Item { id: face; property real value: teller.wide ? 1 : 0; Behavior on value { NumberAnimation { duration: Pace.turn } } }

  // ---- who speaks
  Item {
    id: head
    x: teller.pad; width: parent.width - teller.pad * 2; height: 62
    Sigil { id: logo; anchors.verticalCenter: parent.verticalCenter; size: 27; busy: Services.busy > 0; calling: Services.fresh > 0 || Services.waiting > 0 }
    Column {
      x: 40; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; spacing: 1
      opacity: Math.max(0, face.value * 2 - 1)
      Label { width: parent.width; text: Services.name; font.pixelSize: 14; font.weight: Font.DemiBold }
      Label {
        width: parent.width; font.pixelSize: 11; color: Look.dim
        text: teller.open ? teller.t("out") : Services.busy ? teller.t(Services.busy === 1 ? "busy.one" : "busy").replace("%1", Services.busy) : teller.speech.kind === "answer" ? teller.t("say.answer") : teller.speech.at ? teller.t("say.at").replace("%1", Services.when(teller.speech.at)) : teller.t("ready")
      }
    }
    // Folded: what it is saying, in one line that gives way to the next.
    Item {
      id: brief
      x: 40; width: parent.width - x - (tally.visible ? tally.width + 10 : 0); height: parent.height; clip: true
      opacity: Math.max(0, 1 - face.value * 2); visible: opacity > 0
      readonly property string says: teller.sayOf(teller.slides[teller.at] || "say")
      property string shown: ""
      property string gone: ""
      Component.onCompleted: shown = says
      onSaysChanged: { if (says === shown) return; gone = visible ? shown : ""; shown = says; if (visible) roll.restart(); else roll.complete() }
      property real turn: 1
      NumberAnimation { id: roll; target: brief; property: "turn"; from: 0; to: 1; duration: 420; easing.type: Easing.OutCubic }
      Label { width: parent.width; height: parent.height; y: (1 - brief.turn) * 20; opacity: brief.turn; text: brief.shown; font.pixelSize: 13; font.weight: Font.Medium; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 1.06 }
      Label { visible: brief.turn < 1; width: parent.width; height: parent.height; y: -brief.turn * 20; opacity: 1 - Math.min(1, brief.turn * 1.6); text: brief.gone; font.pixelSize: 13; font.weight: Font.Medium; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 1.06 }
    }
    Rectangle {
      id: tally
      visible: teller.things.length > 0; opacity: Math.max(0, 1 - face.value * 2)
      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: Math.max(22, number.implicitWidth + 14); height: 22; radius: 11; color: Look.fillHover
      Label { id: number; anchors.centerIn: parent; text: teller.things.length; font.pixelSize: 11; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) }
    }
  }

  // ---- the slides
  Item {
    id: window
    y: 58; width: parent.width; height: teller.stage; clip: true
    opacity: teller.wide ? 1 : 0; visible: opacity > 0; Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? 260 : 100 } }
    Spring { id: walk; target: teller.at; kind: Pace.fill }
    component Pill: Press { property alias text: say.text; property bool strong: false; property real most: 400; width: Math.min(most, say.implicitWidth + 24); height: 26; radius: 13; base: strong ? Look.accent : Look.fill; hover: strong ? Qt.lighter(Look.accent, 1.1) : Look.fillHover; Label { id: say; x: 12; width: parent.width - 24; height: parent.height; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 11; font.weight: Font.DemiBold; color: parent.parent.strong ? Look.accentText : Look.text } }
    Repeater {
      model: ScriptModel { values: teller.slides }
      Item {
        id: slide
        required property string modelData
        required property int index
        readonly property real off: index - walk.value
        readonly property var found: teller.thingOf(modelData)
        property var one: ({})
        onFoundChanged: if (found) one = found
        Component.onCompleted: if (found) one = found
        x: teller.pad + off * window.width; width: window.width - teller.pad * 2; height: window.height
        visible: Math.abs(off) < 0.98; opacity: 1 - Math.min(1, Math.abs(off)) * 0.7
        MouseArea { anchors { fill: parent; leftMargin: -teller.pad; rightMargin: -teller.pad } cursorShape: Qt.PointingHandCursor; onClicked: if (slide.modelData === "pc") Store.panelRequested("health", Store.homeScreen); else if (slide.found) teller.pick(slide.found); else teller.wanted()
          // Pulled sideways by hand. In here, because what takes the press first keeps it from whoever is around.
          DragHandler { target: null; yAxis.enabled: false; enabled: teller.count > 1; dragThreshold: 12; property real far: 0; onActiveTranslationChanged: if (active) far = activeTranslation.x; onActiveChanged: { if (!active && Math.abs(far) > 36) teller.go(far < 0 ? 1 : -1); far = 0 } }
        }

        // What it says
        Loader {
          active: slide.modelData === "say"; width: parent.width; height: parent.height
          sourceComponent: Item {
            Beat { id: beat; visible: teller.going; on: teller.going; y: 9 }
            Label { id: voice; x: teller.going ? beat.width + 10 : 0; width: parent.width - x; wrapMode: Text.Wrap; readonly property bool long: text.length > 92; maximumLineCount: long ? 4 : 3; lineHeight: long ? 1.14 : 1.2; verticalAlignment: Text.AlignTop; font.pixelSize: long ? 13 : 15; font.weight: Font.Medium; text: teller.speech.text }
            Pill { id: more; visible: teller.asks || teller.speech.kind === "answer"; y: parent.height - height; strong: teller.asks; text: teller.t(teller.asks ? "tell.review" : "tell.read"); onClicked: teller.wanted() }
            // What there is to see, each one a step away.
            Row {
              visible: !more.visible; y: parent.height - 26; spacing: 5
              component Tag: Press { id: tag; property string service: ""; property string mark: ""; property alias text: word.text; property color ink: Look.accent; signal to(); width: word.x + word.implicitWidth + 11; height: 26; radius: 13; base: Look.fill; onClicked: to()
                ServiceMark { visible: tag.service !== ""; x: 9; anchors.verticalCenter: parent.verticalCenter; service: tag.service; size: 14 }
                Symbol { visible: tag.mark !== ""; x: 9; anchors.verticalCenter: parent.verticalCenter; name: tag.mark; size: 14; color: tag.ink }
                Label { id: word; x: 29; height: parent.height; font.pixelSize: 11; font.weight: Font.DemiBold; font.features: ({ tnum: 1 }) } }
              Repeater { model: teller.kinds; Tag { required property var modelData; service: modelData.id; text: modelData.n; onTo: teller.show("thing " + Services.keyOf(modelData.first)) } }
              Tag { visible: !!teller.next; mark: "event"; text: teller.next ? teller.next.time : ""; onTo: teller.show("event") }
              Tag { visible: pc.score >= 0 && Store.cpuTemp > 0; mark: "cpu"; ink: pc.found ? Look.warn : Look.accent; text: Math.round(Store.cpuTemp) + "°"; onTo: teller.show("pc") }
            }
          }
        }
        // One thing it brought
        Loader {
          active: slide.modelData.indexOf("thing ") === 0; width: parent.width; height: parent.height
          sourceComponent: Item {
            ServiceMark { y: 1; service: slide.one.service || ""; size: 20 }
            Label { id: named; x: 32; width: parent.width - x - (hour.text ? hour.width + 10 : 0); text: slide.one.title || ""; font.pixelSize: 14; font.weight: Font.DemiBold }
            Label { id: hour; anchors.right: parent.right; anchors.baseline: named.baseline; text: slide.one.when || ""; font.pixelSize: 11; color: slide.one.urgent ? Look.warn : Look.dim }
            Label { x: 32; y: 23; width: parent.width - x; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 1.12; verticalAlignment: Text.AlignTop; font.pixelSize: 12; color: Qt.tint(Look.dim, Qt.alpha(Look.text, 0.35)); text: slide.one.line || "" }
            Row {
              x: 32; y: parent.height - 26; spacing: 6
              Pill { id: look; visible: !!slide.one.url; text: teller.t("see"); onClicked: Quickshell.execDetached(["xdg-open", slide.one.url]) }
              Pill { visible: !!slide.one.ask; most: slide.width - 32 - 12 - look.width - over.width; text: slide.one.ask || ""; onClicked: { Services.send(Services.about(slide.one)); teller.at = 0 } }
              Pill { id: over; text: teller.t("dealt"); onClicked: Services.deal(slide.one, true) }
            }
          }
        }
        // The next hour marked
        Loader {
          active: slide.modelData === "event"; width: parent.width; height: parent.height
          sourceComponent: Item {
            Symbol { y: 1; name: "event"; size: 20; color: Look.accent }
            Label { x: 32; width: parent.width - x; text: teller.next ? teller.next.title : ""; font.pixelSize: 14; font.weight: Font.DemiBold }
            Label { x: 32; y: 23; text: teller.next ? (teller.next.left ? teller.t("tell.in").replace("%1", teller.next.left < 60 ? teller.next.left + " min" : Math.floor(teller.next.left / 60) + " h " + ("0" + teller.next.left % 60).slice(-2)) : teller.t("tell.now")) : ""; font.pixelSize: 12; color: Look.dim }
            Label { x: 31; y: 46; text: teller.next ? teller.next.time : ""; font.family: Look.display; font.pixelSize: 38; font.weight: Font.Light; font.features: ({ tnum: 1 }) }
          }
        }
        // The computer
        Loader {
          active: slide.modelData === "pc"; width: parent.width; height: parent.height
          sourceComponent: Item {
            Symbol { y: 1; name: "cpu"; size: 20; color: pc.found ? Look.warn : Look.accent }
            Label { x: 32; width: parent.width - x - (health.visible ? health.width + 10 : 0); text: pc.found ? pc.found.title : teller.t("pc"); font.pixelSize: 14; font.weight: Font.DemiBold }
            Label { id: health; visible: !pc.found; anchors.right: parent.right; y: 2; font.pixelSize: 11; color: Look.dim; text: teller.t("pc.score").replace("%1", pc.score) }
            Label { x: 32; y: 23; width: parent.width - x; text: pc.found ? pc.found.body : pc.line; font.pixelSize: 12; color: Qt.tint(Look.dim, Qt.alpha(Look.text, 0.35)) }
            Pill { visible: !!pc.found; x: 32; y: parent.height - 26; text: teller.t("pc.ask"); onClicked: { Services.send(teller.t("pc.ask.long").replace("%1", pc.found.title + ", " + pc.found.body)); teller.at = 0 } }
            Spark { visible: !pc.found && pc.heat.length > 3; x: 32; y: 50; width: parent.width - x; height: 36; values: pc.heat; span: Math.max(2, pc.heat.length); ceiling: 90; pace: 1 }
            Label { visible: !pc.found && pc.heat.length > 3; x: 32; y: 91; height: 14; font.pixelSize: 10; color: Look.dim; text: teller.t("pc.heat") }
          }
        }
      }
    }
  }
  // One after the other with the wheel too.
  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    enabled: teller.wide && teller.count > 1
    property real sum: 0
    onWheel: function(e) { sum += e.angleDelta.y || e.angleDelta.x; if (Math.abs(sum) < 100 || rest.running) return; teller.go(sum < 0 ? 1 : -1); sum = 0; rest.restart() }
  }
  Timer { id: rest; interval: 160 }

  // ---- where it is, and talking to it
  Item {
    y: 58 + teller.stage; width: parent.width; height: 26 + 36
    opacity: teller.wide ? 1 : 0; visible: opacity > 0; Behavior on opacity { id: veilLow; NumberAnimation { duration: veilLow.targetValue > 0 ? 260 : 80 } }
    Row {
      anchors.horizontalCenter: parent.horizontalCenter; y: 3; visible: teller.count > 1
      Repeater {
        model: teller.count
        MouseArea {
          id: dot
          required property int index
          readonly property bool here: index === teller.at
          width: mark.width + 6; height: 20; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { teller.at = index; teller.pass = 0 }
          Rectangle {
            id: mark
            anchors.centerIn: parent; height: 5; radius: 2.5; color: dot.containsPress ? Look.text : dot.containsMouse ? Look.dim : Look.faint
            width: dot.here ? 22 : 5; Behavior on width { NumberAnimation { duration: Pace.turn; easing.type: Easing.OutCubic } }
            Rectangle { height: 5; radius: 2.5; color: Look.accent; visible: dot.here; width: teller.walking ? Math.max(5, 22 * Math.min(1, teller.pass)) : 22 }
          }
        }
      }
    }
    Press {
      x: teller.pad; y: 26; width: parent.width - teller.pad * 2; height: 36; radius: 18; base: Look.fill; onClicked: teller.wanted()
      Label { x: 14; height: parent.height; width: parent.width - 28 - marks.width; font.pixelSize: 12; color: Look.dim; text: teller.t("say"); opacity: teller.open ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Pace.fade } } }
      Row {
        id: marks
        opacity: teller.open ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 7
        Repeater { model: Services.links.filter(function(l, i, all) { return l.state === "on" && Services.conf.links[l.key + " " + l.id] && all.findIndex(function(o) { return o.id === l.id && Services.conf.links[o.key + " " + o.id] }) === i }).slice(0, 5); ServiceMark { required property var modelData; service: modelData.id; size: 14 } }
      }
      Item {
        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
        opacity: teller.open ? 1 : 0; visible: opacity > 0; Behavior on opacity { NumberAnimation { duration: Pace.fade } }
        readonly property bool busy: Services.task !== ""
        Label { height: parent.height; width: parent.width - (parent.busy ? 34 : fine.visible ? 24 : 0); font.pixelSize: 12; text: parent.busy ? Services.task : Services.last ? Services.last.ask : teller.t("there"); color: parent.busy ? Look.text : Look.dim }
        Beat { visible: parent.busy && teller.open; on: visible; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter }
        Glyph { id: fine; visible: !parent.busy && !!Services.last && !Services.going(Services.last); anchors.right: parent.right; height: parent.height; text: "\u{f012c}"; font.pixelSize: 14; color: Look.accent }
      }
    }
  }
}
