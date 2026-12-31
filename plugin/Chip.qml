import QtQuick
import "."

// A button with a word on it.
Press {
  id: chip
  property string text: ""
  property bool strong: false
  width: word.implicitWidth + 26; height: 32; radius: 10; base: strong ? Look.accent : Look.fill; hover: strong ? Qt.lighter(Look.accent, 1.12) : Look.fillHover; opacity: enabled ? 1 : 0.5
  Label { id: word; anchors.fill: parent; anchors.leftMargin: 13; anchors.rightMargin: 13; horizontalAlignment: Text.AlignHCenter; text: chip.text; font.pixelSize: 12; color: chip.strong ? Look.accentText : Look.text }
}
