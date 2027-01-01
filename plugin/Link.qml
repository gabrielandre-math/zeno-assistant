import QtQuick
import "."

// Words that do something, without a box around them.
Item {
  id: link
  property alias text: word.text
  property color tone: Look.dim
  signal clicked()
  implicitWidth: word.implicitWidth; implicitHeight: 20
  activeFocusOnTab: true
  function type(e) { if (e.isAutoRepeat) return; typed.restart(); clicked() }
  Keys.onReturnPressed: function(e) { type(e) }
  Keys.onSpacePressed: function(e) { type(e) }
  Timer { id: typed; interval: 90 }
  readonly property bool down: area.containsPress || typed.running
  Label {
    id: word
    anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; font.weight: Font.Medium
    color: area.containsMouse || link.activeFocus ? Look.text : link.tone; opacity: link.down ? 0.5 : 1
    Behavior on color { id: tone; ColorAnimation { duration: tone.targetValue && Qt.colorEqual(tone.targetValue, link.tone) ? Pace.unlit : Pace.lit } }
    Behavior on opacity { id: veil; enabled: veil.targetValue === 1; NumberAnimation { duration: Pace.unlit } }
  }
  // The line under it is drawn from the left, and the keyboard draws it too.
  Rectangle { anchors.top: word.bottom; anchors.topMargin: 0; x: 0; height: 1; width: word.width * under.value; color: word.color; opacity: 0.6 * Math.min(1, under.value * 2); visible: under.value > 0.01 }
  Spring { id: under; target: area.containsMouse || link.activeFocus ? 1 : 0; kind: Pace.swap }
  MouseArea { id: area; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: link.clicked() }
}
