import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

// A glass card in the middle of the screen, over everything, with the keyboard.
PanelWindow {
  id: stage
  required property Item anchorItem
  property var bar: null
  property bool open: false
  property bool primed: false
  // Open, but not to be seen yet.
  property bool held: false
  // Already there when it opens: something else brought it.
  property bool brought: false
  // Gone at once, because its picture took over.
  function vanish() { grow.jump(0) }
  property Item focusItem: null
  property real cardWidth: 640
  property real cardHeight: 400
  // Where its middle sits, from the top.
  property real level: 0.5
  // The light that goes into the glass as it opens: how much, and from where. Without a place it comes from under it.
  property real air: 0.42
  property var airFrom: null
  function breathe() { breath.puff() }
  property real radius: Look.panelRadius
  readonly property real t: grow.value
  readonly property alias card: pane
  // What it grows out of on its way to the middle, and goes back to. Without one it comes up where it stands.
  property rect from: Qt.rect(0, 0, 0, 0)
  readonly property bool rooted: from.width > 0
  default property alias body: inside.data
  signal dismissed()

  screen: anchorItem && anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
  visible: open || grow.value > 0.01
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  WlrLayershell.namespace: "zeno"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : primed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
  onOpenChanged: if (!open) { if (!away) grow.jump(0); away = false } else {
    // Its first frame is already on the way: one that shows nothing would be time lost.
    if (brought) { away = true; grow.jump(1) } else if (!held && grow.value < 0.1) grow.value = 0.1
    primed = false; prime.restart(); tall.jump(cardHeight); wide.jump(cardWidth); Qt.callLater(function() { if (stage.open && stage.focusItem) stage.focusItem.forceActiveFocus() })
  }
  // Exclusive until the keyboard is really here: a window that takes long to come up used to let go before it had it.
  Timer { id: prime; property int tries: 0; interval: 60; repeat: true; onRunningChanged: tries = 0; onTriggered: if ((++tries > 1 && here.Window.active) || tries > 25) { stop(); stage.primed = true } }
  Item { id: here }
  Spring { id: grow; target: stage.open && !stage.held && stage.away ? 1 : 0; kind: stage.open ? Pace.open : Pace.close }
  // The first frame of a new window is slow; the movement waits for it.
  property bool away: false
  FrameAnimation { property int seen: 0; running: stage.open && !stage.away; onRunningChanged: seen = 0; onTriggered: if (++seen > 14 || stage.backingWindowVisible) stage.away = true }
  onAwayChanged: if (away && !brought) breath.puff()
  Spring { id: wide; target: stage.cardWidth; kind: Pace.move; rest: 0.1 }
  Spring { id: tall; target: stage.cardHeight; kind: Pace.move; rest: 0.1 }
  MouseArea { anchors.fill: parent; onPressed: stage.dismissed() }
  // A window that opens is what the person wants to see now.
  Connections { target: Store; function onWindowCame(name) { if (stage.open && stage.primed && stage.screen && stage.screen.name === name) stage.dismissed() } }
  mask: Region { item: stage.open ? whole : null }
  Item { id: whole; anchors.fill: parent }

  Item {
    id: pane
    readonly property real w: Math.min(wide.value, stage.width - 40)
    readonly property real h: Math.max(1, tall.value)
    readonly property rect from: stage.from
    readonly property real endX: (parent.width - w) / 2
    readonly property real endY: Math.round(parent.height * stage.level - h / 2)
    readonly property real k: grow.value
    width: stage.rooted ? Math.max(1, from.width + (w - from.width) * k) : w; height: stage.rooted ? Math.max(1, from.height + (h - from.height) * k) : h
    x: stage.rooted ? from.x + (endX - from.x) * k : endX
    y: stage.rooted ? from.y + (endY - from.y) * k : endY + (1 - k) * 14
    scale: stage.rooted ? 1 : 0.82 + 0.18 * grow.value
    // The glass is there in the very first frame, and the movement goes on from it: whoever asked sees at once that it was heard.
    readonly property real least: stage.open && !stage.held ? 0.34 : 0
    opacity: { if (stage.rooted) return Math.max(least, Math.min(1, k * 9)); var m = Math.min(1, Math.max(0, grow.value * 1.9)); return Math.max(least, m < 0.34 ? m * m / 0.34 : m) }
    Tips {}
    Glass { anchors.fill: parent; radius: stage.radius; tint: Look.panel; deep: true }
    Breath { id: breath; anchors.fill: parent; radius: stage.radius; open: stage.open; keeps: false; power: stage.air; span: 1300; origin: stage.airFrom || Qt.point(width / 2, height + 60) }
    MouseArea { anchors.fill: parent }
    // What is in it comes with the second frame: the first has only the glass to draw, and is there sooner.
    Soft { amount: 1 - grow.value; opacity: stage.open && !stage.away ? 0 : Math.max(0, Math.min(1, stage.rooted ? grow.value * 2.4 - 0.2 : grow.value * 1.6 - 0.35)); anchors.fill: parent; Item { id: inside; anchors.fill: parent; clip: true } }
  }
}
