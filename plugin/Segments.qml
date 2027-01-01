import QtQuick
import "."

// A few options in a row. The highlight runs to the chosen one and takes its width; it can also be held and pulled across.
// For the keyboard it is one stop, and the arrows choose.
Rectangle {
  id: seg
  property var options: []
  property var value
  property int size: 13
  property real pad: 26
  property real cell: 30
  signal chosen(var to)
  width: line.width + 6; height: cell + 6; radius: 10; color: Look.fill
  readonly property int real: options.findIndex(function(o) { return o[0] === value })
  // Where the hand left it, until what it changes has answered.
  property int wish: -1
  readonly property int at: wish >= 0 && wish < options.length ? wish : real
  onRealChanged: { wish = -1; waiting.stop() }
  Timer { id: waiting; interval: 6000; onTriggered: seg.wish = -1 }
  function choose(i) { if (i < 0 || i >= options.length || i === real && wish < 0) return; if (i === real) { wish = -1; return } wish = i; waiting.restart(); chosen(options[i][0]) }
  readonly property Item spot: { line.width; var i = hand.pulling ? hand.under : at; return i >= 0 && i < all.count ? all.itemAt(i) : null }

  activeFocusOnTab: enabled
  Keys.onLeftPressed: choose(Math.max(0, at - 1))
  Keys.onRightPressed: choose(Math.min(options.length - 1, at + 1))

  Rectangle {
    visible: seg.spot !== null; x: 3 + left.value; y: 3; width: broad.value; height: seg.cell; radius: 10; color: Look.fillHover
    scale: hold.value
  }
  Spring { id: left; target: seg.spot ? seg.spot.x : 0; kind: Pace.quick; rest: 0.05 }
  Spring { id: broad; target: seg.spot ? seg.spot.width : 0; kind: Pace.quick; rest: 0.05 }
  Spring { id: hold; target: hand.pulling || hand.pressed && hand.under === seg.at ? 1 - Math.min(0.09, 5 / Math.max(1, broad.value)) : 1; kind: Pace.press; rest: 0.0004 }
  Row {
    id: line
    x: 3; y: 3
    Repeater {
      id: all
      model: seg.options
      Item {
        id: one
        required property var modelData
        required property int index
        readonly property bool on: hand.pulling ? hand.under === index : seg.at === index
        readonly property bool over: hand.containsMouse && hand.under === index
        readonly property bool down: hand.pressed && !hand.pulling && hand.began === index && over
        width: word.implicitWidth + seg.pad; height: seg.cell
        Rectangle { anchors.fill: parent; radius: 10; color: Look.fill; opacity: one.on ? 0 : one.down ? 1.6 : one.over ? 1 : 0; Behavior on opacity { id: veil; NumberAnimation { duration: veil.targetValue > 0 ? Pace.lit : Pace.unlit } } }
        Label { id: word; anchors.centerIn: parent; text: one.modelData[1]; font.pixelSize: seg.size; color: one.on || one.over ? Look.text : Look.dim; scale: one.down ? 0.96 : 1; Behavior on color { ColorAnimation { duration: Pace.tint } } Behavior on scale { NumberAnimation { duration: Pace.still(90); easing.type: Easing.OutCubic } } }
      }
    }
  }
  Halo { on: seg.activeFocus; radius: 10; gap: 2 }
  MouseArea {
    id: hand
    // The option the finger came down on, and the one it is over.
    property int began: -1
    property int under: -1
    property bool pulling: false
    property real from: 0
    function find(x) { var n = all.count; if (!n) return -1; for (var i = 0; i < n; i++) { var o = all.itemAt(i); if (o && x - 3 < o.x + o.width) return i } return n - 1 }
    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; preventStealing: true
    onPressed: function(m) { began = under = find(m.x); from = m.x }
    onPositionChanged: function(m) { under = find(m.x); if (pressed && began === seg.at && Math.abs(m.x - from) > 4) pulling = true }
    onReleased: function(m) { var to = pulling || contains(Qt.point(m.x, m.y)) && under === began ? under : -1; pulling = false; seg.choose(to) }
    onCanceled: pulling = false
  }
}
