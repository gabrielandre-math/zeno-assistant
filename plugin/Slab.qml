import QtQuick
import "."

// A card of the desktop: glass that answers to the hand, and stays lit while what came out of it is open.
Item {
  id: card
  property int order: 0
  property bool held: false
  // Lifted by pulling it, or by a long press, to be put somewhere else.
  property bool lifted: false
  // In the gallery it is only a picture of itself.
  property bool flat: false
  property bool gone: false
  // Already in its place when it is made; not to be seen, because something else shows it.
  property bool there: false
  property bool unseen: false
  default property alias body: inside.data
  signal clicked()
  signal near()
  signal pulledTo(real x, real y)
  signal putDown()
  // Taken out of the hand with the button still down.
  function letGo() { if (!lifted) return; press.was = true; lifted = false }
  onHeldChanged: if (!held) back.restart()
  Timer { id: back; interval: 190; onTriggered: { squeeze.velocity = card.give * 30; squeeze.running = true } }
  height: 158
  // Whether a click on it goes anywhere: then the keyboard stops on it, and Enter is the click.
  property bool leads: false
  activeFocusOnTab: leads && !flat
  Keys.onPressed: function(e) { if (!activeFocus || !leads || e.isAutoRepeat || [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].indexOf(e.key) < 0) return; e.accepted = true; tapped.restart(); clicked() }
  Timer { id: tapped; interval: 90 }
  opacity: unseen ? 0 : Math.min(1, come.value * 1.4); scale: (0.86 + 0.14 * come.value) * squeeze.value
  // The same few pixels on every side, whatever its size.
  readonly property real give: 7 / Math.max(1, width, height)
  Spring { id: squeeze; target: card.lifted ? 1 + card.give * 1.4 : press.containsPress && !press.was || tapped.running ? 1 - card.give : card.held ? 1 - card.give * 0.5 : 1; kind: Pace.press; rest: 0.0004 }
  Spring { id: come; target: card.flat ? 1 : 0; kind: Pace.arrive; Component.onCompleted: if (card.there) { target = 1; jump(1) } else if (!card.flat) later.start() }
  onGoneChanged: if (gone) { later.stop(); come.frequency = 22; come.damping = 0.95; come.target = 0 }
  Timer { id: later; interval: 220 + card.order * 80; onTriggered: come.target = 1 }
  Glass { anchors.fill: parent; radius: 28; tint: Look.block; deep: true; lens: !card.flat }
  Rectangle { anchors.fill: parent; radius: 28; color: Look.text; opacity: card.lifted ? 0.05 : press.containsPress ? 0.08 : card.held ? 0.07 : press.containsMouse ? 0.045 : 0; Behavior on opacity { NumberAnimation { duration: Pace.tint } } }
  Splash { id: splash; anchors.fill: parent; radius: 28; visible: !card.lifted; held: press.containsPress }
  MouseArea {
    id: press
    property point grip
    property bool was: false
    anchors.fill: parent; enabled: !card.flat; hoverEnabled: true; cursorShape: card.lifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor; pressAndHoldInterval: 380; preventStealing: true
    onPressed: function(m) { was = false; grip = Qt.point(m.x, m.y); splash.at(m.x, m.y) }
    onPositionChanged: function(m) { if (pressed && !card.lifted && !was && Math.hypot(m.x - grip.x, m.y - grip.y) > 9) { was = true; card.lifted = true } if (card.lifted) { var p = mapToItem(card.parent, m.x, m.y); card.pulledTo(p.x - grip.x, p.y - grip.y) } }
    onReleased: if (card.lifted) { card.lifted = false; card.putDown() }
    onCanceled: if (card.lifted) { card.lifted = false; card.putDown() }
    onContainsMouseChanged: if (containsMouse) card.near()
    onClicked: if (!was) card.clicked()
  }
  Item { id: inside; anchors.fill: parent }
  Halo { on: card.activeFocus; radius: 28 }
}
