pragma Singleton
import QtQuick

// One slow clock for everything that glows or beats while the assistant works. Soft light does not need every frame of the
// monitor: thirty steps a second look the same, and nothing is drawn in between. It stops when nobody needs it.
QtObject {
  id: pace
  property int users: 0
  // Seconds.
  property real now: 0
  property real last: 0
  readonly property Timer clock: Timer {
    interval: 33; repeat: true; running: pace.users > 0
    onRunningChanged: pace.last = Date.now()
    onTriggered: { var t = Date.now(); pace.now = (pace.now + Math.min(0.2, (t - pace.last) / 1000)) % 3600; pace.last = t }
  }
}
