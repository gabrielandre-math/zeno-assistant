import QtQuick
import "."

// Waiting: eight strokes that light in turn, on the slow clock that everything which waits shares.
Item {
  id: turning
  property bool on: true
  property int size: 18
  property color ink: Look.text
  width: size; height: size
  readonly property bool runs: on && visible
  onRunsChanged: count()
  Component.onCompleted: count()
  property bool counted: false
  function count() { if (runs !== counted) { counted = runs; Pace.users += counted ? 1 : -1 } }
  Component.onDestruction: if (counted) Pace.users--
  readonly property int step: runs ? Math.floor(Pace.now * 9) % 8 : 0
  Repeater {
    model: 8
    Rectangle {
      required property int index
      readonly property int ago: (turning.step - index + 8) % 8
      width: Math.max(1.5, turning.size * 0.11); height: turning.size * 0.29; radius: width / 2; antialiasing: true
      x: (turning.size - width) / 2; y: 0; transformOrigin: Item.Center
      transform: [Rotation { origin.x: width / 2; origin.y: turning.size / 2; angle: index * 45 }]
      color: turning.ink; opacity: 1 - 0.8 * ago / 7
    }
  }
}
