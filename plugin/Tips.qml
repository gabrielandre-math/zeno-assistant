import QtQuick
import "."

// The name of what the pointer rests on: of a button that is only a symbol, by its "tip", and the whole of a text that was cut short.
// One for a whole window, and nothing for each thing that has a name: it only looks when the pointer stops.
Item {
  id: tips
  // What it looks through, and the edges it keeps inside of.
  property Item root: parent
  property string text: ""
  // A name comes from the list of names, which is only read the first time one is asked for.
  property bool named: false
  readonly property string said: !named ? text : book.item && Object.keys(book.item.all).length ? book.item.t(text) : ""
  Loader { id: book; active: false; sourceComponent: Words { directory: Qt.resolvedUrl("i18n/tips") } }
  property bool up: false
  property rect zone: Qt.rect(0, 0, 0, 0)
  property point at: Qt.point(0, 0)
  anchors.fill: parent; z: 999
  function over(p) { return p.x >= zone.x && p.y >= zone.y && p.x < zone.x + zone.width && p.y < zone.y + zone.height }
  function hide() { rest.stop(); if (up) { up = false; warm.restart() } }
  // Once one is up, the next one is there almost at once.
  Timer { id: warm; interval: 400 }
  Timer { id: rest; onTriggered: { var f = tips.look(tips.root, tips.at.x, tips.at.y); if (!f) return; tips.zone = tips.root.mapFromItem(f[0], 0, 0, f[0].width, f[0].height); tips.named = f[2]; if (f[2]) book.active = true; tips.text = f[1]; tips.up = true } }
  function look(item, x, y) {
    for (var c = item.children, i = c.length - 1; i >= 0; i--) {
      var k = c[i]
      if (k === tips || !k.visible || k.opacity < 0.05) continue
      var p = item.mapToItem(k, x, y), inside = p.x >= 0 && p.y >= 0 && p.x < k.width && p.y < k.height
      if (k.clip && !inside) continue
      var f = look(k, p.x, p.y)
      if (f) return f
      if (inside && k.tip) return [k, k.tip, true]
      if (inside && k.truncated === true && k.text) return [k, k.text, false]
      // A field with more in it than it shows, while nobody is writing there; never a password.
      if (inside && k.echoMode === TextInput.Normal && !k.activeFocus && k.contentWidth > k.width + 1) return [k, k.text, false]
    }
    return null
  }
  HoverHandler {
    id: near
    parent: tips.root
    onHoveredChanged: if (!hovered) tips.hide()
    onPointChanged: {
      var p = point.position
      if (!hovered || p.x === tips.at.x && p.y === tips.at.y) return
      tips.at = Qt.point(p.x, p.y)
      if (tips.up && tips.over(p)) return
      tips.hide(); rest.interval = warm.running ? 120 : 700; rest.restart()
    }
  }
  // A click has answered the question.
  PointHandler { acceptedButtons: Qt.AllButtons; onActiveChanged: if (active) tips.hide() }

  Loader {
    active: tips.up && tips.said !== "" || fade.running
    opacity: tips.up ? 1 : 0; Behavior on opacity { NumberAnimation { id: fade; duration: Pace.tint } }
    sourceComponent: Rectangle {
      readonly property bool below: tips.zone.y + tips.zone.height + 8 + height <= tips.height
      width: Math.min(word.implicitWidth, 340) + 20; height: word.height + 12
      x: Math.max(4, Math.min(tips.width - width - 4, tips.zone.x + (tips.zone.width - width) / 2))
      y: Math.max(4, below ? tips.zone.y + tips.zone.height + 6 : tips.zone.y - height - 6)
      radius: 10; color: Qt.tint(Look.solid, Look.fillHover); border.width: 1; border.color: Look.line
      Label { id: word; x: 10; y: 6; width: Math.min(implicitWidth, 340); wrapMode: Text.Wrap; maximumLineCount: 8; font.pixelSize: 12; text: tips.said }
    }
  }
}
