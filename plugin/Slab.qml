import QtQuick
import "."

// A card of the desktop: glass that answers to the hand, and stays lit while what came out of it is open.
Item {
  id: card
  property int order: 0
  property bool held: false
  // Lifted by a long press, to be put somewhere else.
  property bool lifted: false
  // In the gallery it is only a picture of itself.
  property bool flat: false
  property bool gone: false
  default property alias body: inside.data
  signal clicked()
  signal near()
  signal pulledTo(real x, real y)
  signal putDown()
  onHeldChanged: if (!held) back.restart()
  Timer { id: back; interval: 190; onTriggered: { squeeze.velocity = 1.6; squeeze.running = true } }
  height: 158
  opacity: Math.min(1, come.value * 1.4); scale: (0.86 + 0.14 * come.value) * squeeze.value
  Spring { id: squeeze; target: card.lifted ? 1.045 : press.pressed ? 0.96 : card.held ? 0.98 : 1; frequency: 30; damping: card.lifted ? 0.6 : 0.42 }
  Spring { id: come; target: card.flat ? 1 : 0; frequency: 13; damping: 0.7; Component.onCompleted: if (!card.flat) later.start() }
  onGoneChanged: if (gone) { later.stop(); come.frequency = 22; come.damping = 0.95; come.target = 0 }
  Timer { id: later; interval: 220 + card.order * 80; onTriggered: come.target = 1 }
  Glass { anchors.fill: parent; radius: 28; tint: Look.block; deep: true; lens: !card.flat }
  Rectangle { anchors.fill: parent; radius: 28; color: Look.text; opacity: card.lifted ? 0.1 : press.pressed ? 0.1 : card.held ? 0.07 : press.containsMouse ? 0.045 : 0; Behavior on opacity { NumberAnimation { duration: 120 } } }
  Splash { id: splash; anchors.fill: parent; radius: 28 }
  MouseArea {
    id: press
    property point grip
    property bool was: false
    anchors.fill: parent; enabled: !card.flat; hoverEnabled: true; cursorShape: card.lifted ? Qt.ClosedHandCursor : Qt.PointingHandCursor; pressAndHoldInterval: 380; preventStealing: true
    onPressed: function(m) { was = false; grip = Qt.point(m.x, m.y); splash.at(m.x, m.y) }
    onPositionChanged: function(m) { if (card.lifted) { var p = mapToItem(card.parent, m.x, m.y); card.pulledTo(p.x - grip.x, p.y - grip.y) } }
    onReleased: if (card.lifted) { card.lifted = false; card.putDown() }
    onCanceled: if (card.lifted) { card.lifted = false; card.putDown() }
    onContainsMouseChanged: if (containsMouse) card.near()
    onClicked: if (!was) card.clicked()
  }
  Item { id: inside; anchors.fill: parent }
}
