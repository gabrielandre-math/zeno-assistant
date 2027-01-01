import QtQuick
import "."

// Where the keyboard is: a soft ring that closes in on what it marks. Nothing is there without it.
Loader {
  id: halo
  property bool on: false
  property real radius: 12
  // How far outside the edge it stands.
  property real gap: 0
  property color ink: Look.accent
  anchors.fill: parent; anchors.margins: -gap
  active: on
  sourceComponent: Rectangle {
    readonly property real out: (1 - near.value) * 5
    anchors.fill: parent; anchors.margins: -out
    radius: halo.radius + halo.gap + out; color: "transparent"
    border.width: 2.5; border.color: Qt.alpha(halo.ink, 0.85)
    opacity: Math.max(0, Math.min(1, near.value * 1.3))
    Spring { id: near; property bool here: false; target: here ? 1 : 0; kind: Pace.quick; Component.onCompleted: here = true }
  }
}
