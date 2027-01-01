pragma Singleton
import QtQuick
import "."

// The colours of the light that goes through the glass and around what the assistant is on: the accent of the theme and
// the two beside it.
QtObject {
  function near(by) { return Qt.hsva((Math.max(0, Look.accent.hsvHue) + by + 1) % 1, Look.accent.hsvSaturation, Math.max(0.85, Look.accent.hsvValue), 1) }
  readonly property color deep: near(-0.13)
  readonly property color sea: near(0)
  readonly property color rose: near(0.13)
  readonly property color pale: Look.pale ? "#dff3ff" : "#f2fdff"
}
