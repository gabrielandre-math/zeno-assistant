import QtQuick
import "."

// One line of a menu. The chosen one goes dark and lights again before anything happens, so that one sees what was chosen.
Press {
  id: row
  property string glyph: ""
  property string text: ""
  property string keys: ""
  property bool danger: false
  // Under the pointer or under the arrows.
  property bool lit: false
  signal taken()
  function take() { if (off.running || on.running || !enabled) return; if (Pace.blink) off.restart(); else taken() }
  Timer { id: off; interval: Pace.blink / 2; onTriggered: on.restart() }
  Timer { id: on; interval: Pace.blink / 2; onTriggered: row.taken() }
  height: 36; radius: 10; give: 0; activeFocusOnTab: false; opacity: enabled ? 1 : 0.4
  base: lit && !off.running ? row.danger ? Qt.alpha(Look.crit, 0.16) : Look.fillHover : "transparent"; hover: base
  act: take
  onClicked: take()
  Glyph { visible: row.glyph !== ""; x: 11; width: 18; height: parent.height; text: row.glyph; font.pixelSize: 15; color: row.danger ? Look.crit : row.lit ? Look.text : Look.dim }
  Label { x: row.glyph ? 38 : 12; width: parent.width - x - (said.text ? said.implicitWidth + 20 : 10); height: parent.height; text: row.text; color: row.danger ? Look.crit : Look.text }
  Label { id: said; anchors.right: parent.right; anchors.rightMargin: 12; height: parent.height; text: row.keys; font.pixelSize: 11; color: Look.faint }
}
