import QtQuick

// The press that opened a menu, carried to a line of it and let go there, in one gesture. What was pressed keeps the
// pointer until the button comes up, so it is there that it is heard.
QtObject {
  id: root
  // What lies at a place of what was pressed: the number of a line, -1 for none or one that is off, -2 outside the menu.
  property var find: null
  signal over(int line)
  signal chosen(int line)
  signal away()
  property Item source: null
  readonly property bool held: source !== null
  property point start: Qt.point(0, 0)
  property real since: 0
  property bool went: false
  // Called as the menu opens, with the MouseArea whose button is down.
  function follow(area) { source = area && area.pressed ? area : null; if (!source) return; went = false; since = Date.now(); start = Qt.point(area.mouseX, area.mouseY) }
  function drop() { source = null }
  readonly property Connections heard: Connections {
    target: root.source
    ignoreUnknownSignals: true
    function onPositionChanged(m) {
      if (Math.hypot(m.x - root.start.x, m.y - root.start.y) > 8) root.went = true
      if (root.went) root.over(Math.max(-1, root.find(root.source, m.x, m.y)))
    }
    function onReleased(m) {
      var i = root.find(root.source, m.x, m.y), brief = Date.now() - root.since < 250 && Math.hypot(m.x - root.start.x, m.y - root.start.y) < 24
      root.source = null
      // A click leaves the menu up; a pull ends where it is let go.
      if (brief || !root.went) return
      if (i >= 0) root.chosen(i); else if (i === -2) root.away()
    }
    function onCanceled() { root.source = null }
  }
}
