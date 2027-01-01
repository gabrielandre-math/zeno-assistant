import QtQuick
import QtQuick.Controls.Basic as C
import "."

// Where a page is: a thin line that shows while it moves, grows under the pointer and goes away by itself.
C.ScrollBar {
  id: rail
  policy: C.ScrollBar.AsNeeded
  padding: 2; minimumSize: 0.06
  readonly property bool near: hovered || pressed
  implicitWidth: 13
  // Sent by the wheel, a page never says that it moves. Its place does.
  property bool stirs: false
  onPositionChanged: if (size < 1) { stirs = true; still.restart() }
  Timer { id: still; interval: 700; onTriggered: rail.stirs = false }
  readonly property bool lit: active || near || stirs
  contentItem: Item {
    Rectangle {
      anchors.right: parent.right; width: 5 + 3 * grow.value; height: parent.height; radius: width / 2
      color: Look.text; opacity: !rail.lit || rail.size >= 1 ? 0 : rail.pressed ? 0.6 : rail.near ? 0.45 : 0.3
      Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? Pace.tint : Pace.ms(320) } }
    }
    Spring { id: grow; target: rail.near ? 1 : 0; kind: Pace.quick }
  }
}
