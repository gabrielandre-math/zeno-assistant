import QtQuick
import Quickshell
import "."

// The right button where something is written: undo, cut, copy, paste and all of it. The keyboard stays in the field, which
// goes on showing what is chosen in it. Lies over the field; the left button and the wheel go through.
MouseArea {
  id: menu
  // The TextInput or TextEdit.
  required property Item edit
  // A password: something may come in, and nothing is shown or goes out.
  property bool secret: false
  property bool up: false
  // On the desktop a field has the keyboard only once it was clicked; until then the button is the desktop's.
  readonly property var home: QsWindow.window
  readonly property bool idle: !edit || !edit.enabled || !!home && home.typing === false
  readonly property bool mine: containsMouse && !idle || up
  onMineChanged: if (mine) Pen.over = menu; else if (Pen.over === menu) Pen.over = null
  Component.onDestruction: if (Pen.over === menu) Pen.over = null

  acceptedButtons: idle ? Qt.NoButton : Qt.RightButton
  hoverEnabled: true
  cursorShape: Qt.IBeamCursor

  Lift { anchors.fill: parent; edit: menu.edit; secret: menu.secret; enabled: !menu.idle }

  property var rows: []
  function build() {
    var e = edit, some = e.selectionEnd > e.selectionStart, free = !e.readOnly, list = []
    if (secret) return [["󰆒", Pen.t("edit.paste"), function() { e.paste() }, false, !e.canPaste]]
    if (free && e.canUndo) list.push(["󰕌", Pen.t("edit.undo"), function() { e.undo() }])
    if (free && e.canRedo) list.push(["󰑎", Pen.t("edit.redo"), function() { e.redo() }])
    if (list.length) list.push(null)
    if (free) list.push(["󰆐", Pen.t("edit.cut"), function() { e.cut() }, false, !some])
    list.push(["󰆏", Pen.t("edit.copy"), function() { e.copy() }, false, !some])
    if (free) list.push(["󰆒", Pen.t("edit.paste"), function() { e.paste() }, false, !e.canPaste])
    if (e.length) list.push(null, ["󰒆", Pen.t("edit.all"), function() { e.selectAll() }])
    return list
  }
  onPressed: function(m) {
    edit.forceActiveFocus(Qt.MouseFocusReason)
    var p = mapToItem(edit, m.x, m.y), at = edit.positionAt(p.x, p.y)
    // What is under the pointer is what the menu is about: what was chosen stays, and elsewhere it is the word.
    if (edit.selectionEnd <= edit.selectionStart || at < edit.selectionStart || at > edit.selectionEnd) {
      edit.cursorPosition = at
      if (!secret && /\S/.test(edit.getText(Math.max(0, at - 1), Math.min(edit.length, at + 1)))) edit.selectWord()
    }
    rows = build(); up = true; sheet.show(mapToItem(null, m.x, m.y))
    edit.Keys.forwardTo = [keys]
  }
  function close() { if (!up) return; up = false; if (edit) edit.Keys.forwardTo = [] }
  // The words may come a moment after the first press of all.
  Connections { target: Pen.words; function onAllChanged() { if (menu.up) menu.rows = menu.build() } }
  Connections { target: menu.edit; function onActiveFocusChanged() { if (!menu.edit.activeFocus) menu.close() } }
  Item { id: keys; Keys.onPressed: function(e) { if (!sheet.item) return; if (!sheet.item.list.key(e)) menu.close() } }

  Loader {
    id: sheet
    property point at
    function show(p) { at = p; active = true; item.begin() }
    active: false; z: 100000
    parent: menu.Window.contentItem; anchors.fill: parent
    sourceComponent: Item {
      id: all
      property alias list: list
      function begin() { list.reset(); born.jump(0); born.running = true; list.follow(menu); if (menu.home && menu.home.over !== undefined) menu.home.over = card }
      Component.onDestruction: if (menu.home && menu.home.over === card) menu.home.over = null
      MouseArea { anchors.fill: parent; visible: menu.up; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: menu.close(); onWheel: menu.close() }
      Spring { id: born; target: 1; kind: Pace.quick }
      Rectangle {
        id: card
        width: 204; height: list.height + 12; radius: 16
        x: Math.max(8, Math.min(sheet.at.x, all.width - width - 8)); y: Math.max(8, sheet.at.y + height + 8 > all.height && sheet.at.y - height > 8 ? sheet.at.y - height : Math.min(sheet.at.y, all.height - height - 8))
        // Opaque: it lies on whatever the field is on.
        color: Look.solid; border.width: 1; border.color: Look.line
        enabled: menu.up; opacity: menu.up ? Math.min(1, born.value * 1.4) : 0; scale: 0.9 + 0.1 * born.value
        Behavior on opacity { id: veil; enabled: veil.targetValue === 0; NumberAnimation { duration: Pace.fade } }
        onOpacityChanged: if (!menu.up && opacity === 0) Qt.callLater(function() { if (!menu.up) sheet.active = false })
        transformOrigin: y < sheet.at.y ? Item.BottomLeft : Item.TopLeft
        Choices { id: list; x: 6; y: 6; width: parent.width - 12; tall: 32; rows: menu.rows; onPicked: menu.close(); onAway: menu.close() }
      }
    }
  }
}
