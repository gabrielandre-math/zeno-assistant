import QtQuick
import "."

// A button with a word on it that says what became of the click: it waits, it is done, or it did not work, always with the
// same width.
Press {
  id: deed
  property string text: ""
  property bool strong: false
  property int size: 12
  property int weight: strong ? Font.Medium : Font.Normal
  property real pad: 28
  // Waiting for what was asked.
  property bool busy: false
  deaf: busy
  // What it says when it is done, if anything; the tick comes without it too.
  property string after: ""
  property string wrong: ""
  property string told: ""
  function done(say) { after = say || ""; told = "done"; rest.restart() }
  function fail(why) { wrong = why || ""; told = "fail"; shake.velocity = 420; shake.running = true; rest.restart() }
  Timer { id: rest; interval: Pace.done; onTriggered: deed.told = "" }
  readonly property string face: busy ? "busy" : told
  readonly property real span: word.implicitWidth + pad
  width: span; height: 34; radius: 10
  base: strong ? Look.accent : Look.fillHover; hover: strong ? Qt.lighter(Look.accent, 1.12) : Qt.tint(base, Qt.alpha(Look.text, 0.07))
  opacity: enabled ? 1 : 0.5
  transform: Translate { x: shake.value }
  Spring { id: shake; target: 0; kind: Pace.shake; rest: 0.05 }
  property color ink: strong ? Look.accentText : Look.text
  Label { id: word; anchors.centerIn: parent; text: deed.text; font.pixelSize: deed.size; font.weight: deed.weight; color: deed.ink; opacity: deed.face === "" ? 1 : 0; scale: deed.face === "" ? 1 : 0.86; Behavior on opacity { NumberAnimation { duration: Pace.tint } } Behavior on scale { NumberAnimation { duration: Pace.still(150); easing.type: Easing.OutCubic } } }
  Loader {
    anchors.centerIn: parent; active: deed.face !== ""
    sourceComponent: Row {
      id: what
      readonly property real room: deed.width - 20
      spacing: 6; opacity: Math.min(1, up.value * 1.3); scale: 0.6 + 0.4 * up.value
      Spring { id: up; property bool set: false; target: set ? 1 : 0; kind: Pace.pop; Component.onCompleted: set = true }
      Turning { visible: deed.face === "busy"; anchors.verticalCenter: parent.verticalCenter; size: 15; ink: deed.ink; on: visible }
      Glyph { visible: deed.face !== "busy"; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; text: deed.face === "fail" ? "󰅖" : "󰄬"; font.pixelSize: 15; color: deed.face === "fail" ? deed.strong ? deed.ink : Look.crit : deed.ink }
      Label { readonly property string say: deed.face === "done" ? deed.after : deed.face === "fail" ? deed.wrong : ""; visible: say !== "" && implicitWidth + 22 <= what.room; anchors.verticalCenter: parent.verticalCenter; text: say; font.pixelSize: deed.size; color: deed.ink }
    }
  }
}
