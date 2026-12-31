import QtQuick
import "."

// The light along the edge of what the assistant is on: still while it waits, going around while it works.
ShaderEffect {
  id: aura
  property bool busy: false
  // What it belongs to is open: bright, and still.
  property bool lit: false
  // Something is waiting to be seen.
  property bool calling: false
  property real radius: 24
  readonly property color tone: Look.accent
  function near(by) { return Qt.hsva((Math.max(0, tone.hsvHue) + by + 1) % 1, tone.hsvSaturation, Math.max(0.85, tone.hsvValue), 1) }
  anchors.fill: parent
  blending: true
  property real time: 0.12
  property real power: strength.value
  property real corner: Math.min(radius, height / 2)
  property size size: Qt.size(width, height)
  property real reach: 22
  property real px: 1 / (Screen.devicePixelRatio || 1)
  property color one: near(0)
  property color two: near(0.13)
  property color three: near(-0.13)
  Spring { id: strength; target: aura.busy || aura.lit ? 1 : aura.calling ? 0.72 : 0.34; frequency: 9; damping: 0.95; rest: 0.004 }
  // It goes around with the slow clock, and stands where it stopped.
  readonly property bool running: busy && visible && !Look.prefs.calm
  property real from: 0
  onRunningChanged: { count(); if (running) { from = Pace.now - time * 5.2; time = Qt.binding(function() { return (Pace.now - aura.from) / 5.2 }) } else time = time % 1 }
  property bool counted: false
  function count() { if (running !== counted) { counted = running; Pace.users += counted ? 1 : -1 } }
  Component.onCompleted: count()
  Component.onDestruction: if (counted) Pace.users--
  fragmentShader: Qt.resolvedUrl("shaders/aura.frag.qsb")
}
