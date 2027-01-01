import QtQuick
import "."

// A switch. Under the finger the knob stretches, it can be pulled across, and it goes where it was sent at once: what it
// turns may take a while to answer, and then it comes back by itself if nothing happened.
Press {
  id: flip
  property bool on: false
  // Where it stands for the hand, before what it turns has answered.
  property bool wish: on
  property int patience: 6000
  onOnChanged: { wish = on; waiting.stop() }
  width: 46; height: 28; radius: 14; base: "transparent"; hover: "transparent"; give: 0; act: turn
  // Whoever listens reads `on` as it was.
  function turn(e) { wish = !on; waiting.restart(); clicked(e || { button: Qt.LeftButton }) }
  Timer { id: waiting; interval: flip.patience; onTriggered: flip.wish = flip.on }

  readonly property real wide: 20 + 5 * grip.value
  readonly property real reach: width - 8 - wide
  property bool pulling: false
  property real pull: 0
  Rectangle {
    anchors.fill: parent; radius: height / 2
    readonly property real share: Math.max(0, Math.min(1, knob.value))
    readonly property color off: Look.fillHover
    color: Qt.rgba(off.r + (Look.accent.r - off.r) * share, off.g + (Look.accent.g - off.g) * share, off.b + (Look.accent.b - off.b) * share, off.a + (1 - off.a) * share)
    Rectangle {
      x: 4 + flip.reach * knob.value; y: 4; width: flip.wide; height: 20; radius: 10
      color: Look.pale ? "#ffffff" : Qt.tint(Look.text, Qt.alpha(Look.accentText, parent.share))
      border.width: Look.pale ? 1 : 0; border.color: Qt.rgba(0, 0, 0, 0.08)
    }
  }
  Spring { id: knob; target: flip.pulling ? flip.pull : flip.wish ? 1 : 0; kind: flip.pulling ? Pace.track : Pace.quick }
  Spring { id: grip; target: hand.pressed || flip.down ? 1 : 0; kind: Pace.quick }
  data: MouseArea {
    id: hand
    property real from: 0
    property bool moved: false
    anchors.fill: parent; cursorShape: Qt.PointingHandCursor; preventStealing: true
    onPressed: function(m) { from = m.x; moved = false }
    onPositionChanged: function(m) {
      if (!moved && Math.abs(m.x - from) < 4) return
      if (!moved) { moved = true; from = m.x }
      flip.pull = Math.max(0, Math.min(1, (flip.wish ? 1 : 0) + (m.x - from) / flip.reach)); flip.pulling = true
    }
    onReleased: function(m) { var to = flip.pull > 0.5; flip.pulling = false; if (moved ? to !== flip.wish : contains(Qt.point(m.x, m.y))) flip.turn(m) }
    onCanceled: flip.pulling = false
  }
}
