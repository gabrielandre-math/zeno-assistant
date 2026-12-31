import QtQuick
import "."

Item {
  id: field
  property alias text: input.text
  property alias input: input
  property string hint: ""
  property string icon: ""
  property int size: 14
  property bool bare: false
  signal accepted()
  implicitHeight: 38

  Rectangle { visible: !field.bare; anchors.fill: parent; radius: Math.min(14, height / 2); color: Look.fill; border.width: input.activeFocus ? 1 : 0; border.color: Look.line }
  Glyph { id: glyph; x: 12; width: field.icon ? field.size + 3 : 0; height: parent.height; text: field.icon; color: Look.dim; font.pixelSize: field.size + 2 }
  TextInput {
    id: input
    anchors.fill: parent
    anchors.leftMargin: field.icon ? glyph.x + glyph.width + 8 : 14
    anchors.rightMargin: 14
    verticalAlignment: TextInput.AlignVCenter
    clip: true
    color: Look.text
    selectionColor: Look.accent
    selectedTextColor: Look.accentText
    font.family: Look.font
    font.pixelSize: field.size
    onAccepted: field.accepted()
    // The caret glides to its place instead of jumping there.
    cursorDelegate: Item {
      width: 2
      Rectangle {
        width: 2; radius: 1; height: parent.height
        x: glide.value - parent.x
        color: Look.accent
        visible: input.activeFocus
      }
    }
  }
  Spring { id: glide; target: input.cursorRectangle.x; frequency: 55; damping: 0.95; rest: 0.05 }
  Label { anchors.fill: input; anchors.leftMargin: 3; text: field.hint; color: Look.faint; font.pixelSize: field.size; visible: input.text.length === 0 }
  MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.IBeamCursor }
}
