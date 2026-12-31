import QtQuick
import QtQuick.Shapes
import qs.Commons
import "."

// The round light that spreads from a click and is gone afterwards. It is only
// built for that moment, and keeps to the shape of what was clicked.
Loader {
  id: splash
  property real radius: 12
  property point from
  property color ink: Look.text
  active: false
  function at(x, y) { if (Style.reduceMotion) return; from = Qt.point(x, y); active = false; active = true }
  sourceComponent: Shape {
    id: light
    property real spread: 0
    property real power: 1
    readonly property real reach: Math.hypot(Math.max(splash.from.x, width - splash.from.x), Math.max(splash.from.y, height - splash.from.y)) * 1.25
    preferredRendererType: Shape.CurveRenderer
    opacity: power
    ShapePath {
      strokeColor: "transparent"
      fillGradient: RadialGradient {
        centerX: splash.from.x; centerY: splash.from.y; focalX: centerX; focalY: centerY; centerRadius: Math.max(1, light.reach * light.spread)
        GradientStop { position: 0; color: Qt.alpha(splash.ink, 0.1) }
        GradientStop { position: 0.72; color: Qt.alpha(splash.ink, 0.24) }
        GradientStop { position: 1; color: Qt.alpha(splash.ink, 0) }
      }
      PathRectangle { width: light.width; height: light.height; radius: Math.min(splash.radius, light.width / 2, light.height / 2) }
    }
    ParallelAnimation {
      running: true
      NumberAnimation { target: light; property: "spread"; from: 0.08; to: 1; duration: 460 / Look.prefs.speed; easing.type: Easing.OutCubic }
      SequentialAnimation { PauseAnimation { duration: 90 } NumberAnimation { target: light; property: "power"; to: 0; duration: 430 / Look.prefs.speed; easing.type: Easing.InOutQuad } }
      onStopped: splash.active = false
    }
  }
}
