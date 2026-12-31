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
  Keys.onReturnPressed: clicked()
  Label { id: word; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 12; font.weight: Font.Medium; color: area.containsMouse || link.activeFocus ? Look.text : link.tone; font.underline: link.activeFocus; Behavior on color { ColorAnimation { duration: 120 } } }
  MouseArea { id: area; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: link.clicked() }
}
