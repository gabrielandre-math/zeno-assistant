import QtQuick
import QtQuick.Shapes
import qs.Commons
import "."

// The soft light that spreads from under the finger. It stays while the finger does and is gone afterwards. It is only
// built for that moment, and keeps to the shape of what was clicked.
Loader {
  id: splash
  property real radius: 12
  property point from
  property color ink: Look.text
  // The finger is still down.
  property bool held: false
  active: false
  function at(x, y) { if (Style.reduceMotion) return; from = Qt.point(x, y); active = false; active = true }
  sourceComponent: Shape {
    id: light
    property real spread: 0
    property real power: 1
    readonly property real reach: Math.hypot(Math.max(splash.from.x, width - splash.from.x), Math.max(splash.from.y, height - splash.from.y)) * 1.3
    preferredRendererType: Shape.CurveRenderer
    opacity: power
    ShapePath {
      strokeColor: "transparent"
      fillGradient: RadialGradient {
        centerX: splash.from.x; centerY: splash.from.y; focalX: centerX; focalY: centerY; centerRadius: Math.max(1, light.reach * light.spread)
        GradientStop { position: 0; color: Qt.alpha(splash.ink, 0.15) }
        GradientStop { position: 0.45; color: Qt.alpha(splash.ink, 0.1) }
        GradientStop { position: 1; color: Qt.alpha(splash.ink, 0) }
      }
      PathRectangle { width: light.width; height: light.height; radius: Math.min(splash.radius, light.width / 2, light.height / 2) }
    }
    NumberAnimation { target: light; property: "spread"; running: true; from: 0.22; to: 1; duration: Pace.ms(420); easing.type: Easing.OutCubic }
    SequentialAnimation {
      running: !splash.held
      PauseAnimation { duration: 60 }
      NumberAnimation { target: light; property: "power"; to: 0; duration: Pace.ms(300); easing.type: Easing.OutQuad }
      ScriptAction { script: splash.active = false }
    }
  }
}
