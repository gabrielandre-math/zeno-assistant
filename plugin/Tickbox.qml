import QtQuick
import "."

// A box to tick, with its words.
Press {
  id: tick
  property string text: ""
  property bool on: false
  height: 32; radius: 9; hover: Look.fillHover
  Rectangle {
    x: 6; anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; radius: 5; color: tick.on ? Look.accent : "transparent"; border.width: tick.on ? 0 : 1.5; border.color: tick.hovered ? Look.dim : Look.faint
    scale: tick.down ? 0.86 : 1
    Behavior on scale { NumberAnimation { duration: Pace.still(110); easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Pace.tint } }
    Glyph { anchors.centerIn: parent; text: "󰄬"; font.pixelSize: 13; color: Look.accentText; scale: pop.value; opacity: Math.min(1, pop.value * 2); Spring { id: pop; target: tick.on ? 1 : 0; kind: tick.on ? Pace.pop : Pace.close } }
  }
  Label { x: 31; width: parent.width - 34; elide: Text.ElideRight; height: parent.height; font.pixelSize: 12; color: tick.on ? Look.text : Look.dim; text: tick.text; Behavior on color { ColorAnimation { duration: Pace.tint } } }
}
