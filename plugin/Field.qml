import QtQuick
import "."

// A line to write in.
Item {
  id: field
  property alias text: input.text
  property alias input: input
  property string hint: ""
  property string icon: ""
  property int size: 14
  property bool bare: false
  // A cross that empties it, for what is looked for.
  property bool clears: icon !== "" && !bare
  // For a password or a key: hidden, with an eye to see it.
  property bool secret: false
  property bool shown: false
  // What is wrong with it, said under it; the first letter typed takes it away.
  property string wrong: ""
  // A number: the arrows up and down add and take this much, ten times as much with Shift.
  property int stride: 0
  function bump(by) { var v = input.validator, n = (parseInt(text) || 0) + by; if (v) n = Math.max(v.bottom, Math.min(v.top, n)); if (String(n) === text) { full(); return } text = n; input.textEdited(); input.editingFinished() }
  signal accepted()
  signal emptied()
  implicitHeight: 38
  function fail(why) { wrong = why || " "; shake.velocity = 420; shake.running = true; input.forceActiveFocus(); input.selectAll() }
  // At its limit it gives a little instead of swallowing the letter in silence.
  function full() { shake.velocity = 150; shake.running = true }
  transform: Translate { x: shake.value }
  Spring { id: shake; target: 0; kind: Pace.shake; rest: 0.05 }

  readonly property color ring: wrong !== "" ? Look.crit : Look.accent
  Rectangle { visible: !field.bare; anchors.fill: parent; radius: Math.min(14, height / 2); color: Look.fill }
  Rectangle {
    visible: !field.bare && near.value > 0.01; anchors.fill: parent; anchors.margins: -6 + 3 * near.value; radius: Math.min(14, field.height / 2) - anchors.margins
    color: "transparent"; border.width: 3; border.color: Qt.alpha(field.ring, 0.32); opacity: Math.max(0, Math.min(1, near.value))
  }
  Rectangle { visible: !field.bare; anchors.fill: parent; radius: Math.min(14, height / 2); color: "transparent"; border.width: 1; border.color: field.ring; opacity: Math.max(0, Math.min(1, near.value * 0.8)) }
  Spring { id: near; target: input.activeFocus && input.enabled ? 1 : field.wrong !== "" ? 0.7 : 0; kind: Pace.swap }
  Glyph { id: glyph; x: 12; width: field.icon ? field.size + 3 : 0; height: parent.height; text: field.icon; color: input.activeFocus ? Look.text : Look.dim; font.pixelSize: field.size + 2 }
  TextInput {
    id: input
    anchors.fill: parent
    anchors.leftMargin: field.icon ? glyph.x + glyph.width + 8 : 14
    anchors.rightMargin: (tail.visible ? tail.width + 8 : 14) + (caps.item && caps.item.visible ? caps.width + 4 : 0)
    verticalAlignment: TextInput.AlignVCenter
    clip: true
    color: Look.text
    selectionColor: Look.accent
    selectedTextColor: Look.accentText
    font.family: Look.font
    font.pixelSize: field.size
    echoMode: field.secret && !field.shown ? TextInput.Password : TextInput.Normal
    activeFocusOnTab: true
    passwordCharacter: "•"
    onAccepted: field.accepted()
    onTextEdited: { field.wrong = ""; if (caps.item && length === 1) caps.item.look() }
    onActiveFocusChanged: { wink.on = true; wink.left = 16; if (!activeFocus) field.shown = false }
    onCursorPositionChanged: { wink.on = true; wink.left = 16; if (activeFocus) wink.restart() }
    Keys.onReleased: function(e) { if (caps.item) caps.item.key(e) }
    Keys.onPressed: function(e) { if (caps.item) caps.item.key(e); if (field.stride && (e.key === Qt.Key_Up || e.key === Qt.Key_Down)) { field.bump((e.key === Qt.Key_Up ? 1 : -1) * field.stride * (e.modifiers & Qt.ShiftModifier ? 10 : 1)); e.accepted = true; return } if (length >= maximumLength && !selectedText && e.text && e.text >= " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier))) field.full(); e.accepted = false }
    // The caret glides to its place instead of jumping there. It blinks while nothing is typed, for a few seconds, and then
    // stays: a field left open does not draw for ever.
    cursorDelegate: Item {
      width: 2
      Rectangle {
        width: 2; radius: 1; height: parent.height
        x: glide.value - parent.x
        color: field.ring
        visible: input.activeFocus
        opacity: wink.on ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 90 } }
      }
    }
  }
  Timer { id: wink; property bool on: true; property int left: 16; interval: 530; repeat: true; running: input.activeFocus && left > 0 && input.Window.active; onTriggered: { left--; on = left <= 0 ? true : !on } }
  Spring { id: glide; target: input.cursorRectangle.x; kind: Pace.track; rest: 0.05 }
  Label { anchors.fill: input; anchors.leftMargin: 3; text: field.hint; color: Look.faint; font.pixelSize: field.size; opacity: input.text.length === 0 && !input.preeditText ? 1 : 0; visible: opacity > 0; Behavior on opacity { id: veil; enabled: veil.targetValue === 1; NumberAnimation { duration: Pace.fade } } }
  EditMenu { anchors.fill: parent; edit: input; secret: field.secret }
  Loader {
    id: caps
    active: field.secret
    anchors.right: parent.right; anchors.rightMargin: tail.visible ? tail.width + 10 : 14; anchors.verticalCenter: parent.verticalCenter
    sourceComponent: Caps { watched: input.activeFocus }
  }
  Press {
    id: tail
    tip: !field.secret ? "clear" : field.shown ? "hide" : "show"
    readonly property bool on: field.secret ? input.length > 0 : field.clears && input.length > 0
    visible: there.value > 0.02; enabled: on; activeFocusOnTab: false
    anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter; width: Math.min(26, field.height - 8); height: width; radius: width / 2
    opacity: Math.max(0, Math.min(1, there.value)); scale: 0.6 + 0.4 * there.value
    onClicked: { if (field.secret) field.shown = !field.shown; else { input.text = ""; input.textEdited(); field.emptied() } input.forceActiveFocus() }
    Spring { id: there; target: tail.on ? 1 : 0; kind: Pace.quick }
    Rectangle { visible: !field.secret; anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: tail.hovered ? Look.dim : Look.faint; Behavior on color { ColorAnimation { duration: Pace.tint } } Glyph { anchors.centerIn: parent; width: 12; height: 12; text: "󰅖"; font.pixelSize: 9; color: Look.solid } }
    Pop { visible: field.secret; anchors.fill: parent; text: field.shown ? "󰈉" : "󰈈"; font.pixelSize: 15; color: Look.dim }
  }
  Loader {
    active: field.wrong.trim() !== ""; y: field.height + 5; x: 2
    sourceComponent: Label { text: field.wrong; font.pixelSize: 11; color: Look.crit; opacity: come.value; transform: Translate { y: (1 - come.value) * -4 } Spring { id: come; property bool set: false; target: set ? 1 : 0; kind: Pace.swap; Component.onCompleted: set = true } }
  }
}
