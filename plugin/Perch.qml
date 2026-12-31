import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."

// The card of the assistant on the wallpaper, under every window, in the corner the person chose.
PanelWindow {
  id: perch
  property string screenName: ""
  readonly property string corner: Look.prefs.corner || "tl"
  readonly property bool low: corner[0] === "b"
  readonly property bool far: corner[1] === "r"
  color: "transparent"
  anchors { top: !low; bottom: low; left: !far; right: far }
  implicitWidth: 330 + 64
  // In steps: every new size is a new set of buffers, and a card that grows would ask for one on each frame.
  implicitHeight: Math.ceil((card.height + 72) / 160) * 160
  exclusiveZone: 0
  WlrLayershell.namespace: "bosun-desk"
  WlrLayershell.layer: WlrLayer.Bottom
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  mask: Region { item: card }
  // The bar pushes it in from its own edge.
  readonly property point pushed: Qt.point(!far && Store.edge === "left" ? Store.band : far && Store.edge === "right" ? -Store.band : 0, !low && Store.edge === "top" ? Store.band : low && Store.edge === "bottom" ? -Store.band : 0)
  readonly property point origin: Qt.point((far ? screen.width - width : 0) + pushed.x, (low ? screen.height - height : 0) + pushed.y)
  Component.onCompleted: Store.watchers++
  Component.onDestruction: Store.watchers--

  // Whether it is in sight: no window of this workspace lies over it.
  readonly property var space: { var m = screen ? Hyprland.monitorFor(screen) : null; return m ? m.activeWorkspace : null }
  readonly property int crowd: space ? space.toplevels.values.length : 0
  readonly property bool bare: {
    if (!crowd) return true
    var l = screen.x + origin.x + card.x, u = screen.y + origin.y + card.y
    return !space.toplevels.values.some(function(h) { var o = h.lastIpcObject; return !o || !o.at || o.at[0] < l + card.width - 40 && o.at[0] + o.size[0] > l + 40 && o.at[1] < u + 180 && o.at[1] + o.size[1] > u + 24 })
  }
  onSpaceChanged: looks.restart()
  onCrowdChanged: looks.restart()
  Timer { id: looks; interval: 350; onTriggered: if (perch.crowd) Hyprland.refreshToplevels() }
  // Nobody tells when a window is dragged away.
  Timer { interval: 6000; repeat: true; running: perch.crowd > 0; onTriggered: Hyprland.refreshToplevels() }

  Slab {
    id: card
    x: perch.far ? perch.width - width - 20 : 20; y: perch.low ? perch.height - height - 20 : 20
    width: 330; height: tall.value
    held: Services.talking && Store.seated === card
    onClicked: Store.talk(card)
    Spring { id: tall; target: aide.implicitHeight; frequency: 15; damping: 0.82; rest: 0.2 }
    GadgetAide { id: aide; anchors.fill: parent; held: card.held; seen: perch.bare; onWanted: Store.talk(card); Component.onCompleted: tall.jump(implicitHeight) }
  }
}
