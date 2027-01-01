import QtQuick
import "."

// How much something sinks under the finger, in pixels and not in a part of its size: `scale: x.value` of what has a touch
// area of its own instead of being a Press.
Spring {
  property MouseArea touch
  property Item of: touch ? touch.parent : null
  property real give: 5
  kind: Pace.press; rest: 0.0004
  target: touch && touch.containsPress && of ? 1 - Math.min(0.08, give / Math.max(1, of.width, of.height)) : 1
}
