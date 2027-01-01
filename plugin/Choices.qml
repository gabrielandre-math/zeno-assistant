import QtQuick
import "."

// The lines of a menu and every way to choose one: the pointer, the arrows, the first letters, and the very press that
// opened the menu, carried to a line and let go there.
Column {
  id: root
  // [symbol, words, what it does, dangerous, off, stays], and null for a rule between two groups. One that stays goes on inside the menu.
  property var rows: []
  property real tall: 36
  property real round: 10
  // 0 to 1 for the line number n while the menu comes up.
  property var due: null
  property int at: -1
  // Said before anything happens, so that the menu goes first; and when nothing was chosen.
  signal picked()
  signal away()

  function reset() { at = -1; typed = ""; pull.drop() }
  function can(i) { var r = rows[i]; return !!r && !r[4] }
  function step(by) { var n = at < 0 && by < 0 ? 0 : at; for (var i = 0; i < rows.length; i++) { n = (n + by + rows.length) % rows.length; if (can(n)) { at = n; return } } }
  function press() { if (can(at)) lines.itemAt(at).line.take() }
  function take(i) { if (!can(i)) return; var r = rows[i]; if (!r[5]) root.picked(); r[2]() }

  // ---- the keyboard. True when the key was for the menu.
  function key(e) {
    var bare = !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
    e.accepted = true
    if (e.key === Qt.Key_Down) step(1)
    else if (e.key === Qt.Key_Up) step(-1)
    else if (e.key === Qt.Key_Home || e.key === Qt.Key_PageUp) { at = -1; step(1) }
    else if (e.key === Qt.Key_End || e.key === Qt.Key_PageDown) { at = 0; step(-1) }
    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { if (!e.isAutoRepeat) press() }
    else if (e.key === Qt.Key_Escape) away()
    else if (bare && e.text > " ") seek(e.text)
    else e.accepted = false
    return e.accepted
  }
  property string typed: ""
  Timer { id: forget; interval: 900; onTriggered: root.typed = "" }
  function plain(s) { return String(s).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase() }
  function seek(c) {
    c = plain(c)
    // The same letter once more goes on to the next line that starts with it.
    var again = typed === c, n = rows.length
    typed = again ? c : typed + c; forget.restart()
    for (var i = 0; i < n; i++) { var j = (Math.max(0, at) + (again ? 1 : 0) + i) % n; if (can(j) && plain(rows[j][1]).indexOf(typed) === 0) { at = j; return } }
    if (typed.length > 1) { typed = ""; seek(c) }
  }

  // ---- one gesture
  readonly property bool held: pull.held
  // From a place in what was pressed to one in here, when the two are in different windows.
  property var place: null
  function follow(area) { pull.follow(area) }
  function under(item, x, y) {
    var p = place ? place(item, x, y) : item.mapToItem(root, x, y)
    if (p.x < -6 || p.x > width + 6 || p.y < -6 || p.y > height + 6) return -2
    for (var i = 0; i < lines.count; i++) { var l = lines.itemAt(i); if (l && p.y >= l.y && p.y < l.y + l.height) return can(i) ? i : -1 }
    return -1
  }
  readonly property Pull pull: Pull { find: root.under; onOver: function(i) { root.at = i } onChosen: function(i) { lines.itemAt(i).line.take() } onAway: root.away() }

  Repeater {
    id: lines
    model: root.rows
    Item {
      id: row
      required property var modelData
      required property int index
      property alias line: entry
      readonly property real come: root.due ? root.due(index) : 1
      width: root.width; height: modelData ? root.tall : 9
      opacity: come; transform: Translate { x: (1 - row.come) * -14 }
      Rectangle { visible: !row.modelData; x: 8; y: 4; width: parent.width - 16; height: 1; color: Look.line }
      MenuLine {
        id: entry
        visible: !!row.modelData; enabled: !!row.modelData && !row.modelData[4]; anchors.fill: parent; radius: root.round; lit: root.at === row.index
        glyph: row.modelData ? row.modelData[0] : ""; text: row.modelData ? row.modelData[1] : ""; danger: !!row.modelData && !!row.modelData[3]
        onHoveredChanged: if (root.held) return; else if (hovered) root.at = row.index; else if (root.at === row.index) root.at = -1
        onTaken: root.take(row.index)
      }
    }
  }
}
