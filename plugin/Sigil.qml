import QtQuick
import qs.Commons as Commons
import "."

// The mark of the assistant: Omarchy's maze in a round pen, in the colours of the light it carries.
// It draws itself when it arrives, stands still while it waits, and lights run through it while it works.
ShaderEffect {
  id: sigil
  property real size: 28
  property bool busy: false
  property bool calling: false
  // Whether it draws itself when it arrives.
  property bool draws: true
  // What it wears on top, as the dot of something that waits.
  property Component wears: null
  Loader { width: sigil.size; height: width; y: (sigil.height - height) / 2; sourceComponent: sigil.wears }
  readonly property bool still: Commons.Style.reduceMotion || Look.prefs.calm === true
  readonly property color tone: Look.accent
  function near(by) { return Qt.hsva((Math.max(0, tone.hsvHue) + by + 1) % 1, Math.min(1, tone.hsvSaturation * 1.1), Look.pale ? Math.min(0.8, tone.hsvValue) : Math.max(0.92, tone.hsvValue), 1) }
  // The halo needs room around the mark.
  readonly property real pad: 9
  implicitWidth: size; implicitHeight: size * 52 / 54
  width: implicitWidth; height: implicitHeight
  blending: true
  property real time: 0
  property real swell: heart.value
  property real drawn: still || !draws ? 1 : 0
  property real pen: size < 24 ? 2.3 : 1.95
  property real px: 54 / size / (Screen.devicePixelRatio || 1)
  // One colour alone, where the three would not be seen.
  property color plain: "transparent"
  property color one: plain.a ? plain : near(0)
  property color two: plain.a ? plain : near(0.14)
  property color three: plain.a ? plain : near(-0.12)
  property color spark: Look.pale ? Look.text : "#ffffff"
  Spring { id: lamp; target: sigil.busy ? 1 : 0; kind: Pace.drift; rest: 0.004 }
  Spring { id: heart; target: sigil.calling ? 1 : 0; kind: Pace.arrive; rest: 0.004 }
  NumberAnimation on drawn { running: sigil.draws && !sigil.still && sigil.visible; from: 0; to: 1; duration: 1100; easing.type: Easing.InOutCubic }
  // It goes on turning until the light is out, and stops where it is.
  readonly property bool turning: visible && !still && (busy || lamp.value > 0.02)
  property real from: 0
  onTurningChanged: { count(); if (turning) { from = Pace.now - time * 4.2; time = Qt.binding(function() { return (((Pace.now - sigil.from) / 4.2) % 1 + 1) % 1 }) } else time = time }
  property bool counted: false
  function count() { if (turning !== counted) { counted = turning; Pace.users += counted ? 1 : -1 } }
  Component.onCompleted: count()
  Component.onDestruction: if (counted) Pace.users--
  function draw() { if (still) return; drawn = 0; again.restart() }
  NumberAnimation { id: again; target: sigil; property: "drawn"; from: 0; to: 1; duration: 1100; easing.type: Easing.InOutCubic }
  fragmentShader: Qt.resolvedUrl("shaders/sigil.frag.qsb")
}
