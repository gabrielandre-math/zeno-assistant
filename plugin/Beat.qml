import QtQuick
import "."

// Three points that say someone is at it.
Row {
  id: beats
  property bool on: true
  spacing: 4
  readonly property bool running: on && visible
  onRunningChanged: count()
  Component.onCompleted: count()
  property bool counted: false
  function count() { if (running !== counted) { counted = running; Pace.users += counted ? 1 : -1 } }
  Component.onDestruction: if (counted) Pace.users--
  Repeater {
    model: 3
    Rectangle {
      id: beat
      required property int index
      // One round lasts 1.24 s, and each point comes a little after the one before.
      readonly property real at: ((Pace.now - index * 0.18) % 1.24 + 1.24) % 1.24
      readonly property real light: at < 0.26 ? at / 0.26 : at < 0.68 ? 1 - (at - 0.26) / 0.42 : 0
      width: 5; height: 5; radius: 2.5; color: Look.accent; opacity: beats.running ? 0.25 + 0.75 * light : 0.25
    }
  }
}
