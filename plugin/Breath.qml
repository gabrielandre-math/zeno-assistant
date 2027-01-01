import QtQuick
import qs.Commons as Commons
import "."

// The light that goes into the glass from where it was touched: put in a panel, under what it shows, it runs to the far
// corners. What the mark opens keeps a little of it while it is open.
ShaderEffect {
  id: breath
  // Where it comes from, seen from the panel.
  property point origin: Qt.point(width / 2, height + 24)
  property real radius: Look.panelRadius
  property bool open: false
  // Some of it stays in the glass while what it belongs to is open.
  property bool keeps: true
  property int span: 1700
  property real power: 0.7
  // How large the clouds of it are. Over a whole screen they are wider, and softer.
  property real grain: 210
  readonly property bool still: Commons.Style.reduceMotion || Look.prefs.calm === true || !Look.prefs.light
  readonly property bool remains: open && keeps && !still && Look.level !== "low"
  property real age: 1
  property real stay: remains ? 1 : 0
  property real flow: 9
  property real corner: radius
  property real px: 1 / (Screen.devicePixelRatio || 1)
  property real ground: Look.pale ? 1 : 0
  property size size: Qt.size(width, height)
  property point from: origin
  property color deep: Brand.deep
  property color sea: Brand.sea
  property color rose: Brand.rose
  property color pale: Brand.pale
  blending: true
  visible: !still && (age < 1 || stay > 0.01)
  function puff() { if (!still) going.restart() }
  NumberAnimation { id: going; target: breath; property: "age"; from: 0; to: 1; duration: Pace.ms(breath.span); easing.type: Easing.Linear }
  Behavior on stay { NumberAnimation { duration: breath.open ? 1400 : 160; easing.type: Easing.InOutSine } }
  Timer {
    property double last: 0
    interval: going.running ? 16 : 40; repeat: true; running: breath.visible && (breath.open || going.running)
    onRunningChanged: last = 0
    onTriggered: { var t = Date.now(); if (last) breath.flow = (breath.flow + Math.min(0.2, (t - last) / 1000) * (0.28 + 1.3 * (1 - breath.age))) % 256; last = t }
  }
  fragmentShader: Qt.resolvedUrl("shaders/breath.frag.qsb")
}
