import QtQuick
import qs.Commons
import "."

// A symbol that changes with what it says: the one that was there sinks while the new one comes up in its place. Turned
// back halfway, it goes back from where it is.
Item {
  id: pop
  property string text: ""
  property color color: Look.text
  property font font
  font.family: Look.icons
  font.pixelSize: 16
  // Under the finger.
  property bool pressed: false
  // Appearing with the panel it is in, it jumps too.
  property bool greets: false
  property string gone: ""
  property string here: ""
  implicitWidth: now.implicitWidth; implicitHeight: now.implicitHeight
  Component.onCompleted: { here = text; pass.jump(1) }
  onTextChanged: {
    if (here === "" || Style.reduceMotion) { here = text; gone = ""; pass.jump(1); return }
    if (text === here) return
    var back = text === gone && pass.value < 0.9, at = Math.max(0, Math.min(1, pass.value))
    gone = here; here = text
    pass.jump(back ? 1 - at : 0); pass.running = true
  }
  onVisibleChanged: if (visible && greets && !Style.reduceMotion) { gone = ""; pass.jump(0.3); pass.running = true }
  Spring { id: pass; target: 1; kind: Pace.pop; onRunningChanged: if (!running) pop.gone = "" }
  Spring { id: squeeze; target: pop.pressed ? 0.84 : 1; kind: Pace.press }
  Glyph { visible: pop.gone !== "" && opacity > 0; anchors.fill: parent; text: pop.gone; color: pop.color; font: pop.font; opacity: Math.max(0, 1 - pass.value * 2.2); scale: (1 - 0.5 * Math.max(0, Math.min(1, pass.value * 1.6))) * squeeze.value }
  Glyph { id: now; anchors.fill: parent; text: pop.here; color: pop.color; font: pop.font; opacity: pop.gone === "" ? 1 : Math.max(0, Math.min(1, pass.value * 1.8)); scale: (0.45 + 0.55 * pass.value) * squeeze.value }
}
