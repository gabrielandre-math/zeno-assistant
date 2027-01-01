import QtQuick
import "."

// The chosen text in the hand: along the same line it moves, to another place to write or to another program it is a copy.
// Lies over the field. A press anywhere but on what is chosen goes on to the field as if this were not here.
Item {
  id: lift
  // The TextInput or TextEdit.
  required property Item edit
  property bool secret: false
  readonly property bool some: !!edit && !secret && edit.selectionEnd > edit.selectionStart
  // A third click takes the whole line: what was chosen a moment ago is not for the hand yet.
  property double chosen: 0
  Connections { target: lift.edit; function onSelectedTextChanged() { lift.chosen = Date.now() } }

  function place(x, y) { var p = mapToItem(edit, x, y); return edit.positionAt(p.x, p.y) }
  function put(text, at, moved) {
    var s = edit.selectionStart, e = edit.selectionEnd
    if (edit instanceof TextInput) text = text.replace(/\s*\n\s*/g, " ")
    if (moved) { if (at >= s && at <= e) return; edit.remove(s, e); if (at > e) at -= e - s }
    var before = edit.length
    edit.insert(at, text); edit.forceActiveFocus(Qt.MouseFocusReason); edit.select(at, at + edit.length - before)
    if (edit.textEdited) edit.textEdited()
  }

  // Twice the word, three times the line.
  function take(at, row) {
    var e = edit, end = /[\n\u2028\u2029]/
    if (row === 1) { e.cursorPosition = at; e.selectWord(); return }
    if (e instanceof TextInput) { e.selectAll(); return }
    var s = at, t = at
    while (s > 0 && !end.test(e.getText(s - 1, s))) s--
    while (t < e.length && !end.test(e.getText(t, t + 1))) t++
    e.select(s, t)
  }

  MouseArea {
    id: area
    property point from
    property int at: 0
    // A click on what is chosen is not seen by the field, so the second and the third of a row are answered here too.
    property int row: 0
    Timer { id: again; interval: Application.styleHints.mouseDoubleClickInterval; onTriggered: area.row = 0 }
    anchors.fill: parent; acceptedButtons: lift.some || again.running ? Qt.LeftButton : Qt.NoButton
    onPressed: function(m) {
      var p = mapToItem(lift.edit, m.x, m.y), r
      if (again.running && Math.hypot(m.x - from.x, m.y - from.y) < 8) { row++; again.restart(); lift.take(at, row); return }
      row = 0; at = lift.place(m.x, m.y); from = Qt.point(m.x, m.y); r = lift.edit.positionToRectangle(at)
      var on = at >= lift.edit.selectionStart && at <= lift.edit.selectionEnd && Math.abs(p.x - r.x) < r.height && p.y >= r.y && p.y <= r.y + r.height
      if (!on || m.modifiers & Qt.ShiftModifier || Date.now() - lift.chosen < 450) m.accepted = false
    }
    onPositionChanged: function(m) { if (pressed && row === 0 && !load.Drag.active && !load.asked && Math.hypot(m.x - from.x, m.y - from.y) > 6) load.go() }
    // Not taken anywhere: it was a click, and the caret goes where it was.
    onClicked: if (!load.asked && row === 0) { lift.edit.deselect(); lift.edit.cursorPosition = at; lift.edit.forceActiveFocus(Qt.MouseFocusReason); again.restart() }
  }

  // Esc on the way puts the text back, and does nothing else: it would also empty the search or close the panel.
  Shortcut { sequence: "Esc"; enabled: load.asked || after.running }
  Timer { id: after; interval: 200 }

  // What goes with the pointer.
  Rectangle {
    id: load
    property bool asked: false
    function go() {
      asked = true; word.text = lift.edit.selectedText.replace(/\s+/g, " ").trim()
      grabToImage(function(r) {
        if (!area.pressed || !lift.some) { asked = false; return }
        Drag.mimeData = { "text/plain": lift.edit.selectedText }; Drag.imageSource = r.url; Drag.active = true
      })
    }
    x: -9999; width: Math.min(280, word.implicitWidth + 20); height: 28; radius: 9; color: Look.solid; border.width: 1; border.color: Look.line
    Label { id: word; x: 10; width: parent.width - 20; height: parent.height; font.pixelSize: 13 }
    Drag.dragType: Drag.Automatic; Drag.supportedActions: Qt.CopyAction; Drag.proposedAction: Qt.CopyAction
    Drag.hotSpot: Qt.point(12, 14)
    Drag.onDragFinished: { Drag.active = false; asked = false; after.restart() }
  }

  DropArea {
    id: into
    property int at: -1
    readonly property bool own: containsDrag && drag.source === load
    anchors.fill: parent; enabled: !!lift.edit && lift.edit.enabled && !lift.edit.readOnly
    // A file is for what lies under the field.
    onEntered: function(d) { if (!d.hasText || d.hasUrls) { d.accepted = false; return } at = lift.place(d.x, d.y) }
    onPositionChanged: function(d) { at = lift.place(d.x, d.y) }
    onExited: at = -1
    onDropped: function(d) { var to = lift.place(d.x, d.y); at = -1; lift.put(d.text, to, d.source === load); d.accept(Qt.CopyAction) }
    // Where it would fall.
    Rectangle {
      readonly property rect spot: into.at < 0 || !lift.edit ? Qt.rect(0, 0, 0, 0) : lift.edit.positionToRectangle(into.at)
      readonly property point corner: into.at < 0 || !lift.edit ? Qt.point(0, 0) : lift.edit.mapToItem(into, spot.x, spot.y)
      visible: into.containsDrag && into.at >= 0; x: corner.x; y: corner.y; width: 2; height: spot.height; radius: 1; color: Look.accent
    }
  }
}
